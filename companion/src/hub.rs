//! The session hub: every player's companion connects here and the hub
//! forwards traffic between them. The host's companion runs one in-process;
//! `mistria-together relay` runs one standalone for people who cannot open a
//! port (both players then connect outwards to it).

use crate::log;
use crate::proto::*;
use anyhow::{anyhow, bail, Result};
use std::collections::HashMap;
use std::net::SocketAddr;
use std::sync::atomic::{AtomicUsize, Ordering};
use std::sync::{Arc, Mutex};
use std::time::{Duration, Instant};
use tokio::net::{TcpListener, TcpStream, UdpSocket};
use tokio::sync::mpsc;

#[derive(Debug, Clone, Default)]
pub struct HubConfig {
    pub password: Option<String>,
    /// When set, only a client presenting this key may take the host role.
    pub host_key: Option<String>,
}

const QUEUE_LIMIT: usize = 8192;
/// A peer whose writer has made no progress for this long is dropped, whatever
/// is queued for it: a client that stops reading holds up to the byte limit
/// until then (X45).
const STALL_LIMIT: Duration = Duration::from_secs(60);

/// Milliseconds since the first call, for cheap progress stamps.
fn now_ms() -> u64 {
    static START: std::sync::OnceLock<Instant> = std::sync::OnceLock::new();
    START.get_or_init(Instant::now).elapsed().as_millis() as u64
}

fn is_stalled(stamp_ms: u64, now: u64, limit: Duration) -> bool {
    now.saturating_sub(stamp_ms) > limit.as_millis() as u64
}
/// Bytes one peer may have queued before it is dropped (a blob frame is ~60 KB,
/// so counting frames alone allowed hundreds of MB). A host feeds a whole
/// world in faster than a guest's connection drains it, so this has to hold
/// the largest transfer plus the traffic around it (R4).
const QUEUE_BYTES_LIMIT: usize = crate::blob::MAX_COMPRESSED + 32 * 1024 * 1024;
const _: () = assert!(QUEUE_BYTES_LIMIT > crate::blob::MAX_COMPRESSED);
/// Connections that have not said who they are yet. A public relay must not be
/// held up by a pile of idle sockets.
const MAX_PRE_HANDSHAKE: usize = 64;
/// Strangers not yet identified that one remote address may hold at once (X31).
/// Loopback is exempt: tests and the rig open many from one machine.
const MAX_PRE_PER_ADDR: usize = 8;

type AddrCounts = Arc<Mutex<HashMap<std::net::IpAddr, usize>>>;
/// The first frame (Hello / Query) of a stranger is small.
const MAX_FIRST_FRAME: usize = 4096;
/// A client that says nothing for this long is gone. Later than the client itself
/// gives up (30 s).
const SILENCE_LIMIT: Duration = Duration::from_secs(35);
/// A peer with more than this waiting on its TCP stream gets no poses there: they
/// would arrive late, all of them, and hold back what matters.
const POSE_QUEUE_LIMIT: usize = 32 * 1024;
const UDP_FRESH: Duration = Duration::from_secs(8);

struct Peer {
    name: String,
    tx: mpsc::Sender<Arc<Vec<u8>>>,
    queued: Arc<AtomicUsize>,
    /// Wakes the connection task when the hub drops this peer, so the others
    /// hear of it and the socket closes at once, not after the idle timeout.
    kick: Arc<tokio::sync::Notify>,
    /// `now_ms()` when the writer last finished a frame or went idle.
    progress: Arc<std::sync::atomic::AtomicU64>,
    udp_token: u64,
    udp_addr: Option<SocketAddr>,
    udp_seen: Instant,
    /// The peer says it gets our datagrams: hearing it does not prove that.
    udp_heard: bool,
    rtt_ms: u32,
}

#[derive(Default)]
struct State {
    peers: HashMap<u8, Peer>,
    tokens: HashMap<u64, u8>,
    host: Option<u8>,
    next_id: u8,
    game_proto: Option<u32>,
    /// The host's farm, for `Query` (farm id, farm name, host name, mod version).
    farm: Option<(String, String, String, String)>,
    /// On a relay without a password of its own: the one the host brought,
    /// which guests of this session must give (V10).
    session_password: Option<String>,
}

/// The password a guest of the current session needs.
fn wanted_password(cfg: &HubConfig, st: &State) -> Option<String> {
    cfg.password.clone().or_else(|| st.session_password.clone())
}

type Shared = Arc<Mutex<State>>;

pub struct Hub {
    pub tcp_addr: SocketAddr,
    tasks: Vec<tokio::task::JoinHandle<()>>,
    state: Shared,
}

impl Hub {
    /// Bind TCP and UDP on the same port and start serving.
    pub async fn start(bind: SocketAddr, cfg: HubConfig) -> Result<Hub> {
        // TCP and UDP share one port number. With a fixed port a clash is an
        // error. With port 0 (any port) UDP is bound first, so the system
        // picks a number UDP may use (Windows reserves whole UDP ranges, and
        // hands out TCP ports in order, so retrying TCP-first stays inside
        // such a range); TCP then takes the same number, and a number whose
        // TCP side is taken is skipped.
        let mut bound = None;
        if bind.port() == 0 {
            let attempts = 20;
            for attempt in 1..=attempts {
                let udp = UdpSocket::bind(bind)
                    .await
                    .map_err(|e| anyhow!("cannot bind UDP {bind}: {e}"))?;
                let addr = udp.local_addr()?;
                match TcpListener::bind(addr).await {
                    Ok(listener) => {
                        bound = Some((listener, addr, udp));
                        break;
                    }
                    Err(e) if attempt == attempts => {
                        return Err(anyhow!("cannot listen on {addr}: {e}"));
                    }
                    Err(_) => {}
                }
            }
        } else {
            // A session that was just stopped can hold the port a moment longer
            // (its connections are still ending), so a taken port is tried
            // again for a while.
            let give_up = Instant::now() + PORT_WAIT;
            let (listener, tcp_addr, udp) = loop {
                match bind_pair(bind).await {
                    Ok(pair) => break pair,
                    Err((e, _))
                        if e.kind() == std::io::ErrorKind::AddrInUse
                            && Instant::now() < give_up =>
                    {
                        tokio::time::sleep(Duration::from_millis(100)).await;
                    }
                    Err((e, what)) => return Err(anyhow!("{what} {bind}: {e}")),
                }
            };
            bound = Some((listener, tcp_addr, udp));
        }
        let (listener, tcp_addr, udp) = bound.expect("a bind attempt either succeeded or returned");
        let udp = Arc::new(udp);
        let state: Shared = Arc::new(Mutex::new(State {
            next_id: 1,
            ..Default::default()
        }));
        let cfg = Arc::new(cfg);

        let udp_task = tokio::spawn(udp_loop(udp.clone(), state.clone()));
        let stats_task = tokio::spawn(stats_loop(state.clone()));
        let accept_state = state.clone();
        let pre_handshake = Arc::new(AtomicUsize::new(0));
        let per_addr: AddrCounts = Arc::new(Mutex::new(HashMap::new()));
        let accept_task = tokio::spawn(async move {
            loop {
                match listener.accept().await {
                    Ok((stream, addr)) => {
                        if pre_handshake.load(Ordering::Relaxed) >= MAX_PRE_HANDSHAKE {
                            drop(stream);
                            continue;
                        }
                        let ip = addr.ip();
                        let counted = !ip.is_loopback();
                        if counted {
                            let mut held = per_addr.lock().unwrap();
                            let n = held.entry(ip).or_insert(0);
                            if *n >= MAX_PRE_PER_ADDR {
                                drop(held);
                                drop(stream);
                                continue;
                            }
                            *n += 1;
                        }
                        pre_handshake.fetch_add(1, Ordering::Relaxed);
                        let _ = stream.set_nodelay(true);
                        tokio::spawn(serve(
                            stream,
                            addr,
                            accept_state.clone(),
                            udp.clone(),
                            cfg.clone(),
                            PreGuard(
                                pre_handshake.clone(),
                                counted.then(|| (per_addr.clone(), ip)),
                            ),
                        ));
                    }
                    Err(e) => {
                        log!("hub: accept failed: {e}");
                        tokio::time::sleep(Duration::from_millis(200)).await;
                    }
                }
            }
        });
        Ok(Hub {
            tcp_addr,
            tasks: vec![accept_task, udp_task, stats_task],
            state,
        })
    }

    pub fn stop(&self) {
        for task in &self.tasks {
            task.abort();
        }
        // Dropping the peers closes their queues, which ends their connections.
        let mut st = self.state.lock().unwrap();
        st.peers.clear();
        st.tokens.clear();
        st.host = None;
        st.session_password = None;
    }
}

impl Drop for Hub {
    fn drop(&mut self) {
        self.stop();
    }
}

/// How long a new session waits for a port that is taken.
const PORT_WAIT: Duration = Duration::from_secs(3);

/// TCP and UDP on the same address; the error says which one failed.
async fn bind_pair(
    bind: SocketAddr,
) -> std::result::Result<(TcpListener, SocketAddr, UdpSocket), (std::io::Error, &'static str)> {
    let tcp = |e| (e, "cannot listen on");
    let listener = TcpListener::bind(bind).await.map_err(tcp)?;
    let addr = listener.local_addr().map_err(tcp)?;
    let udp = UdpSocket::bind(addr)
        .await
        .map_err(|e| (e, "cannot bind UDP"))?;
    Ok((listener, addr, udp))
}

fn random_token() -> u64 {
    use std::collections::hash_map::RandomState;
    use std::hash::{BuildHasher, Hasher};
    let mut h = RandomState::new().build_hasher();
    h.write_u128(
        std::time::SystemTime::now()
            .duration_since(std::time::UNIX_EPOCH)
            .map(|d| d.as_nanos())
            .unwrap_or(0),
    );
    h.finish() | 1
}

/// Queue an encoded frame for a peer. A peer whose queue is full is too far
/// behind to ever catch up, so it is dropped rather than buffering forever.
fn push(state: &mut State, id: u8, bytes: &Arc<Vec<u8>>) {
    let full = match state.peers.get(&id) {
        Some(p) => {
            if p.queued.load(Ordering::Relaxed) + bytes.len() > QUEUE_BYTES_LIMIT {
                true
            } else {
                if p.queued.fetch_add(bytes.len(), Ordering::Relaxed) == 0 {
                    p.progress.store(now_ms(), Ordering::Relaxed);
                }
                let failed = p.tx.try_send(bytes.clone()).is_err();
                if failed {
                    p.queued.fetch_sub(bytes.len(), Ordering::Relaxed);
                }
                failed
            }
        }
        None => false,
    };
    if full {
        log!("hub: player {id} cannot keep up, dropping connection");
        if let Some(p) = state.peers.remove(&id) {
            p.kick.notify_one();
        }
        // Its UDP token must not keep routing datagrams to a dropped peer.
        state.tokens.retain(|_, peer| *peer != id);
    }
}

fn targets(state: &State, from: u8, to: u8) -> Vec<u8> {
    match to {
        TO_ALL => state
            .peers
            .keys()
            .copied()
            .filter(|&id| id != from)
            .collect(),
        TO_HOST => state.host.into_iter().filter(|&id| id != from).collect(),
        id if id != from && state.peers.contains_key(&id) => vec![id],
        _ => Vec::new(),
    }
}

/// Deliver an unreliable payload: over UDP where the receiver has a working
/// UDP path, otherwise over its TCP stream.
fn relay_unreliable(state: &mut State, udp: &UdpSocket, from: u8, to: u8, payload: &[u8]) {
    let now = Instant::now();
    let mut tcp_fallback: Option<Arc<Vec<u8>>> = None;
    for id in targets(state, from, to) {
        let Some(peer) = state.peers.get(&id) else {
            continue;
        };
        match peer.udp_addr {
            Some(addr)
                if peer.udp_heard
                    && now.duration_since(peer.udp_seen) < UDP_FRESH
                    && payload.len() <= MAX_DATAGRAM_PAYLOAD =>
            {
                let pkt = udp_packet(peer.udp_token, UDP_RELAY, Some(from), payload);
                let _ = udp.try_send_to(&pkt, addr);
            }
            _ if peer.queued.load(Ordering::Relaxed) > POSE_QUEUE_LIMIT => {}
            _ => {
                let bytes = tcp_fallback.get_or_insert_with(|| {
                    Arc::new(
                        Frame::Relay {
                            peer: from,
                            kind: RelayKind::Unreliable,
                            payload: payload.to_vec(),
                        }
                        .encode(),
                    )
                });
                let bytes = bytes.clone();
                push(state, id, &bytes);
            }
        }
    }
}

async fn udp_loop(udp: Arc<UdpSocket>, state: Shared) {
    let mut buf = vec![0u8; 2048];
    loop {
        let (n, addr) = match udp.recv_from(&mut buf).await {
            Ok(v) => v,
            Err(_) => {
                // Windows reports ICMP port-unreachable as an error here.
                tokio::time::sleep(Duration::from_millis(5)).await;
                continue;
            }
        };
        let Some(pkt) = parse_udp(&buf[..n]) else {
            continue;
        };
        let mut st = state.lock().unwrap();
        let Some(&id) = st.tokens.get(&pkt.token) else {
            continue;
        };
        let Some(peer) = st.peers.get_mut(&id) else {
            continue;
        };
        peer.udp_addr = Some(addr);
        peer.udp_seen = Instant::now();
        match pkt.kind {
            UDP_HELLO => {
                peer.udp_heard = pkt.body.first() != Some(&0);
                let ack = udp_packet(pkt.token, UDP_ACK, None, &[]);
                let _ = udp.try_send_to(&ack, addr);
            }
            UDP_RELAY if !pkt.body.is_empty() => {
                let to = pkt.body[0];
                relay_unreliable(&mut st, &udp, id, to, &pkt.body[1..]);
            }
            _ => {}
        }
    }
}

async fn stats_loop(state: Shared) {
    let mut tick = tokio::time::interval(Duration::from_secs(2));
    loop {
        tick.tick().await;
        let mut st = state.lock().unwrap();
        let now = now_ms();
        let stalled: Vec<u8> = st
            .peers
            .iter()
            .filter(|(_, p)| {
                p.queued.load(Ordering::Relaxed) > 0
                    && is_stalled(p.progress.load(Ordering::Relaxed), now, STALL_LIMIT)
            })
            .map(|(&id, _)| id)
            .collect();
        for id in stalled {
            log!("hub: player {id} has not read for a minute, dropping connection");
            if let Some(p) = st.peers.remove(&id) {
                p.kick.notify_one();
            }
            st.tokens.retain(|_, peer| *peer != id);
        }
        if st.peers.len() < 2 {
            continue;
        }
        let pings: Vec<PeerPing> = st
            .peers
            .iter()
            .map(|(&id, p)| PeerPing { id, ms: p.rtt_ms })
            .collect();
        let bytes = Arc::new(Frame::Stats { pings }.encode());
        let ids: Vec<u8> = st.peers.keys().copied().collect();
        for id in ids {
            push(&mut st, id, &bytes);
        }
    }
}

/// Counts a connection as "not yet identified" until it is dropped.
struct PreGuard(Arc<AtomicUsize>, Option<(AddrCounts, std::net::IpAddr)>);

impl Drop for PreGuard {
    fn drop(&mut self) {
        self.0.fetch_sub(1, Ordering::Relaxed);
        if let Some((held, ip)) = &self.1 {
            let mut held = held.lock().unwrap();
            if let Some(n) = held.get_mut(ip) {
                *n = n.saturating_sub(1);
                if *n == 0 {
                    held.remove(ip);
                }
            }
        }
    }
}

async fn serve(
    stream: TcpStream,
    addr: SocketAddr,
    state: Shared,
    udp: Arc<UdpSocket>,
    cfg: Arc<HubConfig>,
    pre: PreGuard,
) {
    let (mut rd, mut wr) = stream.into_split();
    let first = tokio::time::timeout(
        Duration::from_secs(8),
        read_frame_max(&mut rd, MAX_FIRST_FRAME),
    )
    .await;
    // `pre` is held until the stranger is admitted: connections waiting out a
    // wrong password count against the limit, so guesses cannot be piled up
    // (S6).
    let mut hello = match first {
        Ok(Ok(Frame::Hello(h))) => h,
        Ok(Ok(Frame::Query { password })) => {
            // A query that brings a password is checked like a join.
            let want = wanted_password(&cfg, &state.lock().unwrap());
            let wrong = matches!((&want, &password), (Some(want), Some(got)) if want != got);
            if wrong {
                tokio::time::sleep(Duration::from_millis(750)).await; // slow down guessing
                let _ = write_frame(
                    &mut wr,
                    &Frame::Bye {
                        reason: "wrong password".into(),
                    },
                )
                .await;
                return;
            }
            // Anyone can ask before the password is checked: a locked session
            // only tells them the id they need, not the names.
            let hide = want.is_some() && password.is_none();
            let reply = {
                let st = state.lock().unwrap();
                match (&st.farm, st.game_proto) {
                    (Some((id, farm, host, ver)), Some(proto)) => Ok(Info {
                        farm_id: id.clone(),
                        farm_name: if hide { String::new() } else { farm.clone() },
                        host_name: if hide { String::new() } else { host.clone() },
                        players: st.peers.len() as u32,
                        game_proto: proto,
                        mod_version: ver.clone(),
                        locked: want.is_some(),
                    }),
                    _ => Err("the host is not in the game yet".to_string()),
                }
            };
            let _ = match reply {
                Ok(info) => write_frame(&mut wr, &Frame::Info(info)).await,
                Err(reason) => write_frame(&mut wr, &Frame::Bye { reason }).await,
            };
            return;
        }
        _ => return,
    };

    // Names are shown in menus and logs: keep them short.
    hello.name = hello.name.chars().take(32).collect();
    let (tx, mut rx) = mpsc::channel::<Arc<Vec<u8>>>(QUEUE_LIMIT);
    let queued = Arc::new(AtomicUsize::new(0));
    let kick = Arc::new(tokio::sync::Notify::new());
    let progress = Arc::new(std::sync::atomic::AtomicU64::new(now_ms()));
    let admitted = admit(
        &state,
        &cfg,
        &hello,
        tx,
        queued.clone(),
        kick.clone(),
        progress.clone(),
    );
    let (id, welcome) = match admitted {
        Ok(v) => v,
        Err(e) => {
            log!("hub: refused {} from {addr}: {e}", hello.name);
            if e.to_string().contains("wrong password") {
                // Slow down password guessing.
                tokio::time::sleep(Duration::from_millis(750)).await;
            }
            let _ = write_frame(
                &mut wr,
                &Frame::Bye {
                    reason: e.to_string(),
                },
            )
            .await;
            return;
        }
    };
    drop(pre);
    log!(
        "hub: {} joined as player {id} ({:?}) from {addr}",
        hello.name,
        hello.role
    );
    if write_frame(&mut wr, &Frame::Welcome(welcome))
        .await
        .is_err()
    {
        remove_peer(&state, id, "connection lost");
        return;
    }

    let mut writer = tokio::spawn(async move {
        use tokio::io::AsyncWriteExt;
        loop {
            progress.store(now_ms(), Ordering::Relaxed);
            let Some(bytes) = rx.recv().await else { break };
            progress.store(now_ms(), Ordering::Relaxed);
            queued.fetch_sub(bytes.len(), Ordering::Relaxed);
            // In chunks, so a slow link that is still taking data keeps
            // showing progress to the stall check.
            let mut failed = false;
            for chunk in bytes.chunks(64 * 1024) {
                if wr.write_all(chunk).await.is_err() {
                    failed = true;
                    break;
                }
                progress.store(now_ms(), Ordering::Relaxed);
            }
            if failed {
                break;
            }
        }
        let _ = wr.shutdown().await;
    });

    let mut writer_done = false;
    loop {
        // A silent connection is a dead one: clients ping every two seconds.
        // If the writer ends first (the peer was dropped for not keeping up, or
        // cannot be written to) the connection is over: announce it at once
        // instead of waiting for the next read to time out.
        let frame = tokio::select! {
            r = tokio::time::timeout(SILENCE_LIMIT, read_frame(&mut rd)) => match r {
                Ok(Ok(f)) => f,
                _ => break,
            },
            _ = &mut writer => {
                writer_done = true;
                break;
            }
            _ = kick.notified() => break,
        };
        let mut st = state.lock().unwrap();
        if !st.peers.contains_key(&id) {
            break;
        }
        match frame {
            Frame::Relay {
                peer: to,
                kind: RelayKind::Unreliable,
                payload,
            } => {
                relay_unreliable(&mut st, &udp, id, to, &payload);
            }
            Frame::Relay {
                peer: to,
                kind,
                payload,
            } => {
                let bytes = Arc::new(
                    Frame::Relay {
                        peer: id,
                        kind,
                        payload,
                    }
                    .encode(),
                );
                for target in targets(&st, id, to) {
                    push(&mut st, target, &bytes);
                }
            }
            Frame::Ping { t, rtt_ms } => {
                if let Some(p) = st.peers.get_mut(&id) {
                    p.rtt_ms = rtt_ms;
                }
                let bytes = Arc::new(Frame::Pong { t }.encode());
                push(&mut st, id, &bytes);
            }
            _ => {}
        }
    }

    remove_peer(&state, id, "left");
    // Not held through the grace period below: the player may host again now.
    drop(udp);
    // Dropping the peer dropped its sender; the writer drains and exits.
    if !writer_done {
        // A writer stuck on a socket nobody reads would hold its queue for
        // ever: end it when the grace period is over (X45).
        if tokio::time::timeout(Duration::from_secs(2), &mut writer)
            .await
            .is_err()
        {
            writer.abort();
        }
    }
}

fn admit(
    state: &Shared,
    cfg: &HubConfig,
    hello: &Hello,
    tx: mpsc::Sender<Arc<Vec<u8>>>,
    queued: Arc<AtomicUsize>,
    kick: Arc<tokio::sync::Notify>,
    progress: Arc<std::sync::atomic::AtomicU64>,
) -> Result<(u8, Welcome)> {
    if hello.wire != WIRE_VERSION {
        bail!("companion version mismatch (theirs speaks protocol {}, this session {WIRE_VERSION}) - update Mistria Together on both sides", hello.wire);
    }
    let mut st = state.lock().unwrap();
    if let Some(pw) = wanted_password(cfg, &st) {
        if hello.password.as_deref() != Some(pw.as_str()) {
            // Only a relay has no host key: its host may not know that the
            // relay's own password is the one that counts there.
            if cfg.host_key.is_none() && cfg.password.is_some() && hello.role == Role::Host {
                bail!("wrong password: this relay has a password of its own, set the farm's password to the same one");
            }
            bail!("wrong password");
        }
    }
    if st.peers.is_empty() {
        st.game_proto = None;
    }
    match hello.role {
        Role::Host => {
            if let Some(key) = &cfg.host_key {
                if hello.host_key.as_deref() != Some(key.as_str()) {
                    bail!("only the player who started this session can host it");
                }
            }
            if st.host.is_some() {
                bail!("this session already has a host");
            }
        }
        Role::Guest => {
            if st.host.is_none() {
                bail!("the host is not in the game yet");
            }
        }
    }
    if let Some(proto) = st.game_proto {
        if proto != hello.game_proto {
            bail!(
                "mod version mismatch ({} is on a different version of Mistria Together)",
                hello.name
            );
        }
    }
    if st.peers.len() >= MAX_PEERS {
        bail!("the session is full");
    }
    let mut id = st.next_id;
    while id == 0 || id >= TO_HOST || st.peers.contains_key(&id) {
        id = id.wrapping_add(1);
    }
    st.next_id = id.wrapping_add(1);
    st.game_proto = Some(hello.game_proto);
    if hello.role == Role::Host {
        st.host = Some(id);
        // A hub with a host key runs inside the host's own companion, which
        // set `cfg.password` already.
        st.session_password = hello
            .password
            .clone()
            .filter(|p| !p.is_empty() && cfg.host_key.is_none());
        st.farm = Some((
            hello.farm_id.clone().unwrap_or_default(),
            hello.farm_name.clone().unwrap_or_default(),
            hello.name.clone(),
            hello.mod_version.clone(),
        ));
    }

    let mut udp_token = random_token();
    while st.tokens.contains_key(&udp_token) {
        udp_token = udp_token.wrapping_add(2);
    }
    let roster: Vec<PeerInfo> = st
        .peers
        .iter()
        .map(|(&pid, p)| PeerInfo {
            id: pid,
            name: p.name.clone(),
        })
        .collect();
    let joined = Arc::new(
        Frame::PeerJoined(PeerInfo {
            id,
            name: hello.name.clone(),
        })
        .encode(),
    );
    let others: Vec<u8> = st.peers.keys().copied().collect();
    for other in others {
        push(&mut st, other, &joined);
    }
    st.tokens.insert(udp_token, id);
    st.peers.insert(
        id,
        Peer {
            name: hello.name.clone(),
            tx,
            queued,
            kick,
            progress,
            udp_token,
            udp_addr: None,
            udp_seen: Instant::now(),
            udp_heard: true,
            rtt_ms: 0,
        },
    );
    let host = st.host.unwrap_or(0);
    Ok((
        id,
        Welcome {
            id,
            host,
            udp_token,
            peers: roster,
        },
    ))
}

fn remove_peer(state: &Shared, id: u8, why: &str) {
    let mut st = state.lock().unwrap();
    if let Some(peer) = st.peers.remove(&id) {
        st.tokens.remove(&peer.udp_token);
        log!("hub: {} (player {id}) {why}", peer.name);
    } else {
        // Already dropped (queue overflow): still clear its token.
        st.tokens.retain(|_, v| *v != id);
    }
    let left = Arc::new(Frame::PeerLeft { id }.encode());
    let others: Vec<u8> = st.peers.keys().copied().collect();
    if st.host == Some(id) {
        // The world lives in the host's game: without it there is no session.
        st.host = None;
        st.farm = None;
        st.session_password = None;
        let bye = Arc::new(
            Frame::Bye {
                reason: "the host left".into(),
            }
            .encode(),
        );
        for other in others {
            push(&mut st, other, &bye);
            st.peers.remove(&other);
        }
        st.tokens.clear();
    } else {
        for other in others {
            push(&mut st, other, &left);
        }
    }
}

#[cfg(test)]
mod stall_tests {
    use super::*;

    #[test]
    fn a_stall_is_judged_by_the_last_progress() {
        let limit = Duration::from_secs(60);
        assert!(!is_stalled(1_000, 30_000, limit));
        assert!(!is_stalled(1_000, 61_000, limit));
        assert!(is_stalled(1_000, 61_001, limit));
        assert!(!is_stalled(5_000, 1_000, limit));
    }
}
