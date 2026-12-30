//! Carries hub connections over a message network that knows its players by a
//! number (Steam). Nothing else in the companion knows about it: the guest's
//! side offers a local address to connect to (a gate), the host's side connects
//! to its own hub, and between the two the bytes travel as messages.
//!
//! Reliable messages carry the TCP stream, unreliable ones the UDP datagrams.

use crate::log;
use anyhow::{anyhow, Result};
use std::collections::HashMap;
use std::net::SocketAddr;
use std::sync::atomic::{AtomicU16, AtomicU32, Ordering};
use std::sync::{Arc, Mutex};
use std::time::Duration;
use tokio::io::{AsyncReadExt, AsyncWriteExt};
use tokio::net::{TcpListener, TcpStream, UdpSocket};
use tokio::sync::mpsc;

#[derive(Debug, Clone, Copy, PartialEq, Eq)]
pub enum Sent {
    Ok,
    /// Too much is waiting to be sent: try again in a moment.
    Full,
    /// This player cannot be reached.
    Gone,
}

/// The message network. Reliable messages arrive once and in order.
pub trait Wire: Send + Sync + 'static {
    fn send(&self, to: u64, reliable: bool, data: &[u8]) -> Sent;
}

#[derive(Debug)]
pub enum Event {
    Message {
        from: u64,
        reliable: bool,
        data: Vec<u8>,
    },
    /// The network gave up on this player.
    Lost(u64),
}

const OPEN: u8 = 1;
const DATA: u8 = 2;
const CLOSE: u8 = 3;
const DATAGRAM: u8 = 4;

/// Bytes of the stream in one message.
const CHUNK: usize = 16 * 1024;
/// Chunks that may wait for the local side; one that stops reading is dropped.
const QUEUE: usize = 2048;
/// Connections one player may hold open to this host.
const MAX_PER_PLAYER: usize = 8;
/// How long a full send queue is waited for before the connection is given up.
const FULL_LIMIT: Duration = Duration::from_secs(60);

/// A connection is known by the player, the number the guest gave it, and which
/// side opened it (both players can be guests of each other's address).
#[derive(Debug, Clone, Copy, PartialEq, Eq, Hash)]
struct Key {
    player: u64,
    conn: u32,
    ours: bool,
}

struct Link {
    to_local: mpsc::Sender<Vec<u8>>,
    datagrams: Local,
}

/// Where a datagram from the other side goes on this computer.
#[derive(Clone)]
enum Local {
    /// The host's side: a socket connected to the hub.
    Hub(Arc<UdpSocket>),
    /// The guest's side: the gate's socket, to whoever last wrote to it.
    Gate(Arc<UdpSocket>, Arc<Mutex<Option<SocketAddr>>>),
}

pub struct Tunnel {
    wire: Arc<dyn Wire>,
    links: Mutex<HashMap<Key, Link>>,
    gates: tokio::sync::Mutex<HashMap<u64, SocketAddr>>,
    /// Port of the hub on this computer that others may reach; 0 = none.
    hub_port: AtomicU16,
    next_conn: AtomicU32,
    tasks: Mutex<Vec<tokio::task::JoinHandle<()>>>,
}

fn message(kind: u8, key: Key, payload: &[u8]) -> Vec<u8> {
    let mut out = Vec::with_capacity(6 + payload.len());
    out.push(kind);
    out.push(u8::from(key.ours));
    out.extend_from_slice(&key.conn.to_le_bytes());
    out.extend_from_slice(payload);
    out
}

/// The kind, the connection as this side knows it, and the payload.
fn parse(from: u64, data: &[u8]) -> Option<(u8, Key, &[u8])> {
    let (head, payload) = data.split_at_checked(6)?;
    let key = Key {
        player: from,
        conn: u32::from_le_bytes(head[2..6].try_into().ok()?),
        ours: head[1] == 0,
    };
    Some((head[0], key, payload))
}

/// Sent by the side that opened the connection, so its sender is the guest.
pub fn from_guest(data: &[u8]) -> bool {
    data.get(1) == Some(&1)
}

/// The answer to a guest who may not come in, if `data` asks for that.
pub fn refusal(data: &[u8]) -> Option<Vec<u8>> {
    let (kind, key, _) = parse(0, data)?;
    (kind == OPEN && !key.ours).then(|| message(CLOSE, key, &[]))
}

impl Tunnel {
    pub fn start(wire: Arc<dyn Wire>, mut events: mpsc::UnboundedReceiver<Event>) -> Arc<Tunnel> {
        let seed = crate::bridge::new_epoch()
            .bytes()
            .fold(7u32, |n, b| n.wrapping_mul(31).wrapping_add(u32::from(b)));
        let tunnel = Arc::new(Tunnel {
            wire,
            links: Default::default(),
            gates: Default::default(),
            hub_port: AtomicU16::new(0),
            next_conn: AtomicU32::new(seed),
            tasks: Default::default(),
        });
        let weak = Arc::downgrade(&tunnel);
        tokio::spawn(async move {
            while let Some(event) = events.recv().await {
                let Some(tunnel) = weak.upgrade() else { break };
                match event {
                    Event::Message { from, data, .. } => tunnel.receive(from, &data),
                    Event::Lost(player) => {
                        tunnel
                            .links
                            .lock()
                            .unwrap()
                            .retain(|key, _| key.player != player);
                    }
                }
            }
        });
        tunnel
    }

    /// Let others reach the hub on this port, or nobody (`None`).
    pub fn host(&self, port: Option<u16>) {
        self.hub_port.store(port.unwrap_or(0), Ordering::Relaxed);
        if port.is_none() {
            self.links.lock().unwrap().retain(|key, _| key.ours);
        }
    }

    /// The players who are connected to the hub on this computer.
    pub fn guests(&self) -> Vec<u64> {
        let links = self.links.lock().unwrap();
        links.keys().filter(|k| !k.ours).map(|k| k.player).collect()
    }

    pub fn is_hosting(&self) -> bool {
        self.hub_port.load(Ordering::Relaxed) != 0
    }

    /// The local address that leads to this player's hub.
    pub async fn gate(self: &Arc<Self>, player: u64) -> Result<SocketAddr> {
        let mut gates = self.gates.lock().await;
        if let Some(addr) = gates.get(&player) {
            return Ok(*addr);
        }
        let (listener, udp) = local_pair().await?;
        let addr = listener.local_addr()?;
        gates.insert(player, addr);
        let udp = Arc::new(udp);
        let client = Arc::new(Mutex::new(None));
        let latest = Arc::new(AtomicU32::new(0));

        let weak = Arc::downgrade(self);
        let local = Local::Gate(udp.clone(), client.clone());
        let newest = latest.clone();
        let accept = tokio::spawn(async move {
            loop {
                let Ok((stream, _)) = listener.accept().await else {
                    tokio::time::sleep(Duration::from_millis(100)).await;
                    continue;
                };
                let Some(tunnel) = weak.upgrade() else { break };
                let conn = tunnel.next_conn.fetch_add(1, Ordering::Relaxed);
                newest.store(conn, Ordering::Relaxed);
                let key = Key {
                    player,
                    conn,
                    ours: true,
                };
                let rx = tunnel.add(key, local.clone());
                tokio::spawn(tunnel.pump(key, stream, rx, true));
            }
        });
        let weak = Arc::downgrade(self);
        let datagrams = tokio::spawn(async move {
            let mut buf = vec![0u8; 65536];
            loop {
                let Ok((n, from)) = udp.recv_from(&mut buf).await else {
                    tokio::time::sleep(Duration::from_millis(20)).await;
                    continue;
                };
                let Some(tunnel) = weak.upgrade() else { break };
                *client.lock().unwrap() = Some(from);
                let key = Key {
                    player,
                    conn: latest.load(Ordering::Relaxed),
                    ours: true,
                };
                tunnel
                    .wire
                    .send(player, false, &message(DATAGRAM, key, &buf[..n]));
            }
        });
        self.tasks.lock().unwrap().extend([accept, datagrams]);
        Ok(addr)
    }

    fn add(&self, key: Key, datagrams: Local) -> mpsc::Receiver<Vec<u8>> {
        let (to_local, rx) = mpsc::channel(QUEUE);
        self.links.lock().unwrap().insert(
            key,
            Link {
                to_local,
                datagrams,
            },
        );
        rx
    }

    fn receive(self: &Arc<Self>, from: u64, data: &[u8]) {
        let Some((kind, key, payload)) = parse(from, data) else {
            return;
        };
        match kind {
            OPEN if !key.ours => self.open(key),
            DATA => {
                let mut links = self.links.lock().unwrap();
                let known = match links.get(&key) {
                    Some(link) => link.to_local.try_send(payload.to_vec()).is_ok(),
                    None => false,
                };
                if !known {
                    // Ended here, or its reader fell too far behind.
                    links.remove(&key);
                    drop(links);
                    self.send_close(key);
                }
            }
            // What arrived before it is still written out: see `pump`.
            CLOSE => {
                self.links.lock().unwrap().remove(&key);
            }
            DATAGRAM => {
                let local = self
                    .links
                    .lock()
                    .unwrap()
                    .get(&key)
                    .map(|l| l.datagrams.clone());
                match local {
                    Some(Local::Hub(udp)) => {
                        let _ = udp.try_send(payload);
                    }
                    Some(Local::Gate(udp, client)) => {
                        let to = *client.lock().unwrap();
                        if let Some(to) = to {
                            let _ = udp.try_send_to(payload, to);
                        }
                    }
                    None => {}
                }
            }
            _ => {}
        }
    }

    /// Another player connects to the hub on this computer.
    fn open(self: &Arc<Self>, key: Key) {
        let port = self.hub_port.load(Ordering::Relaxed);
        let held = {
            let links = self.links.lock().unwrap();
            links
                .keys()
                .filter(|k| !k.ours && k.player == key.player)
                .count()
        };
        if port == 0 || held >= MAX_PER_PLAYER {
            self.send_close(key);
            return;
        }
        let Some(udp) = hub_socket(port) else {
            self.send_close(key);
            return;
        };
        let udp = Arc::new(udp);
        // Known from here on, so data that follows at once is kept for it.
        let rx = self.add(key, Local::Hub(udp.clone()));
        let tunnel = self.clone();
        tokio::spawn(async move {
            let hub = SocketAddr::from(([127, 0, 0, 1], port));
            let Ok(stream) = TcpStream::connect(hub).await else {
                tunnel.links.lock().unwrap().remove(&key);
                tunnel.send_close(key);
                return;
            };
            let wire = tunnel.wire.clone();
            let back = tokio::spawn(async move {
                let mut buf = vec![0u8; 65536];
                loop {
                    match udp.recv(&mut buf).await {
                        Ok(n) => {
                            wire.send(key.player, false, &message(DATAGRAM, key, &buf[..n]));
                        }
                        // The hub's port is closed for the moment.
                        Err(_) => tokio::time::sleep(Duration::from_millis(20)).await,
                    }
                }
            });
            tunnel.pump(key, stream, rx, false).await;
            back.abort();
        });
    }

    /// One connection, until either side ends it.
    async fn pump(
        self: Arc<Self>,
        key: Key,
        stream: TcpStream,
        mut rx: mpsc::Receiver<Vec<u8>>,
        announce: bool,
    ) {
        let _ = stream.set_nodelay(true);
        let (mut rd, mut wr) = stream.into_split();
        let outgoing = async {
            if announce && !self.send_all(message(OPEN, key, &[]), key.player).await {
                return;
            }
            let mut buf = vec![0u8; CHUNK];
            loop {
                let n = match rd.read(&mut buf).await {
                    Ok(0) | Err(_) => break,
                    Ok(n) => n,
                };
                if !self
                    .send_all(message(DATA, key, &buf[..n]), key.player)
                    .await
                {
                    return;
                }
            }
            self.send_all(message(CLOSE, key, &[]), key.player).await;
        };
        // Ends when the link is removed and everything before that is written.
        let incoming = async {
            while let Some(bytes) = rx.recv().await {
                if wr.write_all(&bytes).await.is_err() {
                    break;
                }
            }
            let _ = wr.shutdown().await;
        };
        let theirs = tokio::select! {
            () = outgoing => false,
            () = incoming => true,
        };
        self.links.lock().unwrap().remove(&key);
        if theirs {
            // Harmless when the other side was the one that closed.
            self.send_close(key);
        }
    }

    /// Tell the other side that a connection is over; it must not be lost.
    fn send_close(self: &Arc<Self>, key: Key) {
        let tunnel = self.clone();
        tokio::spawn(async move {
            tunnel.send_all(message(CLOSE, key, &[]), key.player).await;
        });
    }

    async fn send_all(&self, bytes: Vec<u8>, to: u64) -> bool {
        let give_up = tokio::time::Instant::now() + FULL_LIMIT;
        loop {
            match self.wire.send(to, true, &bytes) {
                Sent::Ok => return true,
                Sent::Gone => return false,
                Sent::Full if tokio::time::Instant::now() >= give_up => {
                    log!("steam: {to} takes no more data, giving up the connection");
                    return false;
                }
                Sent::Full => tokio::time::sleep(Duration::from_millis(10)).await,
            }
        }
    }
}

impl Drop for Tunnel {
    fn drop(&mut self) {
        for task in self.tasks.lock().unwrap().drain(..) {
            task.abort();
        }
    }
}

/// A UDP socket that talks to the hub on this computer.
fn hub_socket(port: u16) -> Option<UdpSocket> {
    let socket = std::net::UdpSocket::bind(("127.0.0.1", 0)).ok()?;
    socket.connect(("127.0.0.1", port)).ok()?;
    socket.set_nonblocking(true).ok()?;
    UdpSocket::from_std(socket).ok()
}

/// TCP and UDP on one free port, reachable from this computer only.
async fn local_pair() -> Result<(TcpListener, UdpSocket)> {
    let any = SocketAddr::from(([127, 0, 0, 1], 0));
    for _ in 0..20 {
        let udp = UdpSocket::bind(any).await?;
        if let Ok(tcp) = TcpListener::bind(udp.local_addr()?).await {
            return Ok((tcp, udp));
        }
    }
    Err(anyhow!("no free local port"))
}
