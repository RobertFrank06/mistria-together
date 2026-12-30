//! The companion's network side: one connection to a session hub, kept alive
//! for as long as the paired game has a save loaded.

use crate::blob::{self, Assembler};
use crate::bridge::{Control, GameInfo, OutMsg, SharedPublished, ToGame, ToNet};
use crate::hub::{Hub, HubConfig};
use crate::log;
use crate::proto::*;
use anyhow::{anyhow, Result};
use serde_json::json;
use std::collections::VecDeque;
use std::net::SocketAddr;
use std::sync::mpsc::Sender;
use std::time::{Duration, Instant};
use tokio::net::{TcpStream, UdpSocket};
use tokio::sync::mpsc::{self, UnboundedReceiver};

#[derive(Debug, Clone)]
pub struct NetConfig {
    /// `host:port` of the hub to connect to.
    pub hub_addr: String,
    pub role: Role,
    pub password: Option<String>,
    pub host_key: Option<String>,
}

/// What the player wants the companion to be doing.
#[derive(Debug, Clone, PartialEq)]
pub enum Desired {
    Off,
    /// Host from this machine, or through a relay when `relay` is set.
    Host {
        port: u16,
        relay: Option<String>,
    },
    Join {
        addr: String,
    },
}

/// An embedded hub this companion is hosting on.
pub struct LocalHub {
    pub hub: Hub,
    pub key: String,
}

pub struct NetOptions {
    pub initial: Desired,
    pub password: Option<String>,
    /// A hub started ahead of time (so its port is known to the caller).
    pub hub: Option<LocalHub>,
    pub published: SharedPublished,
    /// Id of our LAN beacon, so the listener can ignore it.
    pub beacon_id: String,
}

enum Ended {
    /// The game changed under us (quit, new save, went back to the title).
    Game(Option<GameInfo>),
    /// The player picked something else in the menu.
    Control(Control),
    /// The connection ended; tell the player why and retry.
    Lost(String),
    /// The bridge is gone: shut down.
    Stop,
}

/// Nothing heard for this long: the connection is given up. Longer than TCP needs
/// to try again after 15 s without Wi-Fi (its pauses double: 1, 2, 4, 8, 16 s).
const SILENCE_LIMIT: Duration = Duration::from_secs(30);
const RETRY_DELAY: Duration = Duration::from_secs(3);
const UDP_OK_WINDOW: Duration = Duration::from_secs(6);
/// How long a player who had a place keeps asking when told the session is
/// full. After a link hiccup the hub may still hold the old connection: it
/// drops a silent one after 35 s, and one that reads nothing after 60 s.
const SEAT_WAIT: Duration = Duration::from_secs(60);
/// Shown meanwhile. The mod sends a farmhand back to the title when the state
/// is "error" and the text says the session is full, so this must be neither.
const SEAT_WAITING: &str = "waiting for your place in the session to free up";

/// A place this companion was welcomed into, until the player picks something
/// else or leaves the save.
struct Seat {
    desired: Desired,
    sid: String,
    /// The first "full" answer since the last welcome.
    full_since: Option<Instant>,
}

impl Seat {
    /// Whether this refusal is worth asking again, and not yet the final word.
    fn waits_out(&mut self, reason: &str, now: Instant) -> bool {
        reason.contains("session is full")
            && now.duration_since(*self.full_since.get_or_insert(now)) < SEAT_WAIT
    }
}

fn status(to_game: &Sender<ToGame>, state: &str, detail: impl Into<String>) {
    let _ = to_game.send(ToGame::Status {
        state: state.into(),
        detail: detail.into(),
    });
}

fn system(to_game: &Sender<ToGame>, value: serde_json::Value) {
    let _ = to_game.send(ToGame::Msg {
        from: -1,
        unreliable: false,
        json: value.to_string(),
    });
}

fn is_ready(game: &Option<GameInfo>) -> bool {
    game.as_ref().map(|g| g.ready).unwrap_or(false)
}

fn desired_from(control: &Control) -> Desired {
    let port = if control.port >= 1.0 && control.port <= 65535.0 {
        control.port as u16
    } else {
        crate::proto::default_port()
    };
    match control.mode.as_str() {
        "host" => Desired::Host {
            port,
            relay: Some(control.relay.trim())
                .filter(|r| !r.is_empty())
                .map(with_default_port),
        },
        "join" if !control.addr.trim().is_empty() => Desired::Join {
            addr: control.addr.trim().to_string(),
        },
        _ => Desired::Off,
    }
}

/// `control.json` asking for something beside the session: about a farm
/// (`query`), to invite a Steam friend (`invite`), or who may join (`access`).
fn is_aside(control: &Control) -> bool {
    match control.mode.as_str() {
        "query" | "invite" => !control.addr.trim().is_empty(),
        "access" => true,
        _ => false,
    }
}

fn do_aside(published: &SharedPublished, control: &Control) {
    match control.mode.as_str() {
        "invite" => crate::steam::invite(&control.addr),
        "access" => crate::steam::invite_only(control.access == "invite"),
        _ => start_query(published, control),
    }
}

async fn query_hub(addr: &str, password: Option<String>) -> Result<Info> {
    let steam = crate::steam::parse_address(addr).is_some();
    let addr = resolve(addr).await?;
    let mut stream = tokio::time::timeout(Duration::from_secs(6), TcpStream::connect(addr))
        .await
        .map_err(|_| anyhow!("no answer from {addr}"))?
        .map_err(|e| anyhow!("cannot reach {addr}: {e}"))?;
    write_frame(&mut stream, &Frame::Query { password }).await?;
    match tokio::time::timeout(first_answer(steam), read_frame(&mut stream)).await {
        Ok(Ok(Frame::Info(i))) => Ok(i),
        Ok(Ok(Frame::Bye { reason })) => Err(anyhow!("{reason}")),
        Ok(Ok(_)) => Err(anyhow!(
            "unexpected reply (is that a Mistria Together host?)"
        )),
        Ok(Err(_)) | Err(_) if steam => Err(anyhow!("{STEAM_SILENT}")),
        Ok(Err(e)) => Err(anyhow!("{e}")),
        Err(_) => Err(anyhow!("no reply from {addr}")),
    }
}

/// Ask a host about its farm in the background; the answer is published in
/// `link.json` for the game's menu. Never disturbs a running session.
fn start_query(published: &SharedPublished, control: &Control) {
    let addr = control.addr.trim().to_string();
    let password = Some(control.password.clone()).filter(|p| !p.is_empty());
    {
        let mut p = published.lock().unwrap();
        p.info = None;
        p.info_error.clear();
        p.info_addr = addr.clone();
        p.info_nonce = control.nonce;
    }
    let nonce = control.nonce;
    let published = published.clone();
    tokio::spawn(async move {
        let result = query_hub(&addr, password).await;
        let mut p = published.lock().unwrap();
        if p.info_addr != addr || p.info_nonce != nonce {
            return; // a newer query replaced this one
        }
        match result {
            Ok(i) => p.info = Some(i),
            Err(e) => {
                log!("no answer about the farm at {addr}: {e}");
                p.info_error = e.to_string();
            }
        }
    });
}

struct State {
    desired: Desired,
    password: Option<String>,
    game: Option<GameInfo>,
    published: SharedPublished,
}

impl State {
    fn apply_control(&mut self, control: &Control) {
        self.desired = desired_from(control);
        if control.mode == "host" {
            crate::steam::hosting(control.nonce, control.access == "invite");
        }
        self.password = Some(control.password.clone()).filter(|p| !p.is_empty());
    }

    /// Returns false when the bridge is gone.
    fn apply(&mut self, msg: Option<ToNet>) -> bool {
        match msg {
            Some(ToNet::Game(g)) => self.game = g,
            Some(ToNet::Control(c)) if is_aside(&c) => do_aside(&self.published, &c),
            Some(ToNet::Control(c)) => self.apply_control(&c),
            Some(ToNet::Out(_)) => {}
            None => return false,
        }
        true
    }
}

/// Runs until the bridge goes away.
pub async fn run(
    opts: NetOptions,
    mut from_bridge: UnboundedReceiver<ToNet>,
    to_game: Sender<ToGame>,
) {
    let mut st = State {
        desired: opts.initial,
        password: opts.password,
        game: None,
        published: opts.published.clone(),
    };
    let mut hub: Option<LocalHub> = opts.hub;
    let mut hub_password = st.password.clone();
    let published = opts.published;
    let beacon_id = opts.beacon_id.clone();
    let mut seat: Option<Seat> = None;
    loop {
        // Another choice, another game or the title screen: a newcomer again.
        if seat.as_ref().is_some_and(|s| {
            !st.game
                .as_ref()
                .is_some_and(|g| g.ready && g.sid == s.sid && st.desired == s.desired)
        }) {
            seat = None;
        }

        {
            let mut p = published.lock().unwrap();
            (p.mode, p.addr) = match &st.desired {
                Desired::Off => ("off".to_string(), String::new()),
                Desired::Host { relay, .. } => {
                    ("host".to_string(), relay.clone().unwrap_or_default())
                }
                Desired::Join { addr } => ("join".to_string(), addr.clone()),
            };
        }

        // Keep the embedded hub in step with what is wanted.
        let want_port = match &st.desired {
            Desired::Host { port, relay: None } => Some(*port),
            _ => None,
        };
        match want_port {
            None => {
                if hub.is_some() {
                    // Let it tell the others that the host has left.
                    tokio::time::sleep(Duration::from_millis(300)).await;
                }
                hub = None
            }
            Some(port) => {
                let stale = hub
                    .as_ref()
                    .map(|h| {
                        (port != 0 && h.hub.tcp_addr.port() != port) || hub_password != st.password
                    })
                    .unwrap_or(false);
                if stale {
                    hub = None;
                }
                if hub.is_none() {
                    let key = format!(
                        "{}{}",
                        crate::bridge::new_epoch(),
                        crate::bridge::new_epoch()
                    );
                    let cfg = HubConfig {
                        password: st.password.clone(),
                        host_key: Some(key.clone()),
                    };
                    match Hub::start(SocketAddr::from(([0, 0, 0, 0], port)), cfg).await {
                        Ok(started) => {
                            log!("hosting on port {}", started.tcp_addr.port());
                            hub_password = st.password.clone();
                            hub = Some(LocalHub { hub: started, key });
                        }
                        Err(e) => {
                            status(&to_game, "error", format!("cannot host: {e}"));
                            if !st.apply(from_bridge.recv().await) {
                                return;
                            }
                            continue;
                        }
                    }
                }
            }
        }

        // Steam friends reach the hub on this computer, once the farm is open.
        let farm = hub
            .as_ref()
            .filter(|_| is_ready(&st.game))
            .map(|h| crate::steam::Farm {
                port: h.hub.tcp_addr.port(),
                name: match (&st.password, &st.game) {
                    (None, Some(g)) => g.farm_name.clone(),
                    _ => String::new(),
                },
                locked: st.password.is_some(),
            });
        crate::steam::want(st.game.is_some(), farm);

        if st.desired == Desired::Off || !is_ready(&st.game) {
            let detail = match (&st.desired, &st.game) {
                (Desired::Off, _) => "not connected",
                (_, None) => "waiting for the game",
                (_, Some(_)) => "waiting for you to load a save",
            };
            status(&to_game, "idle", detail);
            if !st.apply(from_bridge.recv().await) {
                return;
            }
            continue;
        }

        let info = st.game.clone().expect("ready game");
        let (cfg, announce) = match &st.desired {
            Desired::Host { relay: None, .. } => {
                let h = hub.as_ref().expect("hub running");
                let port = h.hub.tcp_addr.port();
                (
                    NetConfig {
                        hub_addr: format!("127.0.0.1:{port}"),
                        role: Role::Host,
                        password: st.password.clone(),
                        host_key: Some(h.key.clone()),
                    },
                    Some((beacon_id.clone(), port)),
                )
            }
            Desired::Host {
                relay: Some(addr), ..
            } => (
                NetConfig {
                    hub_addr: addr.clone(),
                    role: Role::Host,
                    password: st.password.clone(),
                    host_key: None,
                },
                None,
            ),
            Desired::Join { addr } => (
                NetConfig {
                    hub_addr: addr.clone(),
                    role: Role::Guest,
                    password: st.password.clone(),
                    host_key: None,
                },
                None,
            ),
            Desired::Off => unreachable!(),
        };
        status(
            &to_game,
            "connecting",
            format!("connecting to {}", cfg.hub_addr),
        );
        let mut welcomed = false;
        let ended = session(
            &cfg,
            &info,
            announce,
            &mut from_bridge,
            &to_game,
            &published,
            &mut welcomed,
        )
        .await;
        if welcomed {
            seat = Some(Seat {
                desired: st.desired.clone(),
                sid: info.sid.clone(),
                full_since: None,
            });
        }
        match ended {
            Ended::Stop => return,
            Ended::Game(g) => st.game = g,
            Ended::Control(c) => {
                system(&to_game, json!({ "t": "bye", "reason": "disconnected" }));
                st.apply_control(&c);
            }
            Ended::Lost(reason) => {
                log!("disconnected: {reason}");
                let held = seat
                    .as_mut()
                    .is_some_and(|s| s.waits_out(&reason, Instant::now()));
                let told = if held { SEAT_WAITING } else { &reason };
                system(&to_game, json!({ "t": "bye", "reason": told }));
                // Some refusals can never succeed by trying again: wait for the
                // player to change something instead of hammering the host.
                let fatal = !held && is_fatal_refusal(&reason);
                if held {
                    status(&to_game, "connecting", SEAT_WAITING);
                } else if fatal {
                    status(&to_game, "error", reason.clone());
                } else {
                    status(&to_game, "error", format!("{reason} - retrying"));
                }
                let retry_at = tokio::time::Instant::now()
                    + if fatal {
                        Duration::from_secs(24 * 3600)
                    } else {
                        RETRY_DELAY
                    };
                let before = (st.desired.clone(), st.game.as_ref().map(|g| g.sid.clone()));
                loop {
                    tokio::select! {
                        _ = tokio::time::sleep_until(retry_at) => break,
                        msg = from_bridge.recv() => {
                            // Choosing something in the menu, even the same
                            // farm again, is asking for another try now: the
                            // password may be new, or a slot free.
                            let asked = matches!(&msg, Some(ToNet::Control(c)) if !is_aside(c));
                            if !st.apply(msg) { return; }
                            let now = (st.desired.clone(), st.game.as_ref().map(|g| g.sid.clone()));
                            if asked || now != before || !is_ready(&st.game) { break; }
                        }
                    }
                }
            }
        }
    }
}

/// Refusals from the host that retrying cannot fix.
fn is_fatal_refusal(reason: &str) -> bool {
    ["wrong password", "session is full", "version mismatch"]
        .iter()
        .any(|k| reason.contains(k))
}

/// Add the default port when `addr` has none. A bare IPv6 address such as
/// `fe80::1` (more than one colon, no brackets) is a host, not host:port.
fn with_default_port(addr: &str) -> String {
    let bare_v6 = addr.matches(':').count() > 1 && !addr.starts_with('[');
    if bare_v6 {
        return format!("[{addr}]:{}", crate::proto::default_port());
    }
    let has_port = addr
        .rsplit_once(':')
        .map(|(_, p)| p.parse::<u16>().is_ok())
        .unwrap_or(false)
        && !addr.ends_with(']');
    if has_port {
        addr.to_string()
    } else {
        format!("{addr}:{}", crate::proto::default_port())
    }
}

async fn resolve(addr: &str) -> Result<SocketAddr> {
    if let Some(player) = crate::steam::parse_address(addr) {
        return crate::steam::gate(player).await;
    }
    let with_port = with_default_port(addr);
    let mut addrs: Vec<SocketAddr> = tokio::net::lookup_host(&with_port)
        .await
        .map_err(|e| anyhow!("cannot resolve {with_port}: {e}"))?
        .collect();
    addrs.sort_by_key(|a| !a.is_ipv4());
    addrs
        .into_iter()
        .next()
        .ok_or_else(|| anyhow!("{with_port} has no address"))
}

/// How long the other side may take to say its first word. Steam first has to find a
/// way between two computers that never talked; the game's menu waits a little longer.
fn first_answer(steam: bool) -> Duration {
    Duration::from_secs(if steam { 25 } else { 8 })
}

/// Through Steam the local end always answers: silence is the friend's.
const STEAM_SILENT: &str = "no answer from your friend over Steam";

async fn connect(cfg: &NetConfig, info: &GameInfo) -> Result<(TcpStream, Welcome, SocketAddr)> {
    let steam = crate::steam::parse_address(&cfg.hub_addr).is_some();
    let addr = resolve(&cfg.hub_addr).await?;
    let mut stream = tokio::time::timeout(Duration::from_secs(6), TcpStream::connect(addr))
        .await
        .map_err(|_| {
            anyhow!("no answer from {addr} (is the host running, and the port reachable?)")
        })?
        .map_err(|e| anyhow!("cannot reach {addr}: {e}"))?;
    let _ = stream.set_nodelay(true);
    let hello = Frame::Hello(Hello {
        wire: WIRE_VERSION,
        game_proto: info.proto,
        mod_version: info.mod_version.clone(),
        name: if info.name.is_empty() {
            "Player".into()
        } else {
            info.name.clone()
        },
        role: cfg.role,
        password: cfg.password.clone(),
        host_key: cfg.host_key.clone(),
        farm_id: Some(info.farm_id.clone()).filter(|s| !s.is_empty()),
        farm_name: Some(info.farm_name.clone()).filter(|s| !s.is_empty()),
    });
    write_frame(&mut stream, &hello).await?;
    match tokio::time::timeout(first_answer(steam), read_frame(&mut stream)).await {
        Ok(Ok(Frame::Welcome(w))) => Ok((stream, w, addr)),
        Ok(Ok(Frame::Bye { reason })) => Err(anyhow!("{reason}")),
        Ok(Ok(_)) => Err(anyhow!(
            "unexpected reply from {addr} (is that a Mistria Together host?)"
        )),
        Ok(Err(_)) | Err(_) if steam => Err(anyhow!("{STEAM_SILENT}")),
        Ok(Err(e)) => Err(anyhow!("connection to {addr} failed: {e}")),
        Err(_) => Err(anyhow!("{addr} did not answer the handshake")),
    }
}

async fn session(
    cfg: &NetConfig,
    info: &GameInfo,
    announce: Option<(String, u16)>,
    from_bridge: &mut UnboundedReceiver<ToNet>,
    to_game: &Sender<ToGame>,
    published: &SharedPublished,
    welcomed: &mut bool,
) -> Ended {
    let current = match cfg.role {
        Role::Host if cfg.host_key.is_some() => "host",
        Role::Host => "host-relay",
        Role::Guest => "join",
    };
    let (stream, welcome, hub_addr) = match connect(cfg, info).await {
        Ok(v) => v,
        Err(e) => return Ended::Lost(e.to_string()),
    };
    *welcomed = true;
    let (mut rd, mut wr) = stream.into_split();
    // Reading a frame must not be interrupted: the bytes already read would be
    // lost and the stream with them. So it has a task of its own, and the loop
    // below only waits for whole frames (S7).
    let (frame_tx, mut frames) = mpsc::channel::<Frame>(64);
    let reader = tokio::spawn(async move {
        while let Ok(frame) = read_frame(&mut rd).await {
            if frame_tx.send(frame).await.is_err() {
                break;
            }
        }
    });
    let me = welcome.id;
    log!(
        "connected to {hub_addr} as player {me}{}",
        if welcome.host == me {
            " (host)".to_string()
        } else {
            format!(", host is player {}", welcome.host)
        }
    );
    system(
        to_game,
        json!({ "t": "welcome", "id": me, "host": welcome.host, "peers": welcome.peers }),
    );
    let connected_state = if cfg.role == Role::Host {
        "hosting"
    } else {
        "connected"
    };
    status(
        to_game,
        connected_state,
        format!("{} player(s) online", welcome.peers.len() + 1),
    );
    let mut peer_count = welcome.peers.len() + 1;
    let players = std::sync::Arc::new(std::sync::atomic::AtomicU32::new(peer_count as u32));
    let beacon = announce.map(|(id, port)| {
        // A locked session does not tell the network its names (as the hub's
        // answer to a query does not).
        let locked = cfg.password.is_some();
        let name = if locked {
            String::new()
        } else if info.name.is_empty() {
            "Player".to_string()
        } else {
            info.name.clone()
        };
        let farm_name = if locked {
            String::new()
        } else {
            info.farm_name.clone()
        };
        crate::lan::announce(
            id,
            name,
            port,
            locked,
            (info.farm_id.clone(), farm_name),
            players.clone(),
        )
    });

    // All TCP writes go through one task so big file transfers interleave
    // with ordinary messages instead of blocking them.
    let (tx, mut rx) = mpsc::channel::<Vec<u8>>(256);
    let writer = tokio::spawn(async move {
        use tokio::io::AsyncWriteExt;
        while let Some(bytes) = rx.recv().await {
            // A line that died without a word would hold this, and then everything
            // that waits for a place in the queue, for many minutes.
            match tokio::time::timeout(SILENCE_LIMIT, wr.write_all(&bytes)).await {
                Ok(Ok(())) => {}
                _ => break,
            }
        }
    });

    let bind: SocketAddr = if hub_addr.is_ipv4() {
        "0.0.0.0:0".parse().unwrap()
    } else {
        "[::]:0".parse().unwrap()
    };
    let udp = match UdpSocket::bind(bind).await {
        Ok(s) => {
            let _ = s.connect(hub_addr).await;
            Some(s)
        }
        Err(_) => None,
    };
    let mut udp_acked: Option<Instant> = None;
    let udp_ok =
        |acked: Option<Instant>| acked.map(|t| t.elapsed() < UDP_OK_WINDOW).unwrap_or(false);
    let udp_hello = |heard: bool| udp_packet(welcome.udp_token, UDP_HELLO, None, &[heard as u8]);
    let mut udp_buf = vec![0u8; 2048];
    let mut assembler = Assembler::new();
    let mut blob_id: u32 = 0;
    // N3: transfers go out one after another on this connection, so a world
    // snapshot's two files (terrain, then world) never interleave.
    let (blob_q, mut blob_rx) = mpsc::unbounded_channel::<(serde_json::Value, u32)>();
    let blob_sender = {
        let (dir, tx) = (info.dir.clone(), tx.clone());
        tokio::spawn(async move {
            let mut waiting: VecDeque<(serde_json::Value, u32)> = VecDeque::new();
            loop {
                if waiting.is_empty() {
                    match blob_rx.recv().await {
                        Some(next) => waiting.push_back(next),
                        None => break,
                    }
                }
                while let Ok(next) = blob_rx.try_recv() {
                    queue_transfer(&dir, &mut waiting, next);
                }
                let Some((req, id)) = waiting.pop_front() else {
                    continue;
                };
                if let Err(e) = blob::send(&dir, &req, id, tx.clone()).await {
                    log!("file transfer failed: {e}");
                }
            }
        })
    };
    // N9: unpacking a received file (up to 64 MB) runs off this loop, one
    // file at a time so the game gets them in the order they arrived.
    let (unpack_q, mut unpack_rx) = mpsc::unbounded_channel::<blob::Complete>();
    let unpacker = {
        let (dir, to_game) = (info.dir.clone(), to_game.clone());
        tokio::spawn(async move {
            let mut written = Vec::new();
            let mut n: u32 = 0;
            while let Some(done) = unpack_rx.recv().await {
                n = n.wrapping_add(1);
                let dir = dir.clone();
                match tokio::task::spawn_blocking(move || blob::unpack(&dir, n, done)).await {
                    Ok(Ok((done, path))) => {
                        written.push(path);
                        system(
                            &to_game,
                            json!({
                                "t": "blob", "from": done.from, "kind": done.kind, "file": done.file, "meta": done.meta,
                            }),
                        );
                    }
                    Ok(Err(e)) => log!("dropped a file transfer: {e}"),
                    Err(e) => log!("dropped a file transfer: {e}"),
                }
            }
            written
        })
    };
    let started = Instant::now();
    let mut rtt_ms: u32 = 0;
    let mut last_frame = Instant::now();
    let mut told_coming: Option<Instant> = None;
    let mut tick = tokio::time::interval(Duration::from_secs(1));
    let mut ticks: u64 = 0;

    let ended = loop {
        tokio::select! {
            frame = frames.recv() => {
                let Some(frame) = frame else {
                    break Ended::Lost("connection to the host was lost".into());
                };
                last_frame = Instant::now();
                match frame {
                    Frame::Msg { peer, kind: MsgKind::Blob, payload } => {
                        // Only the host sends a world, and the host receives none.
                        if welcome.host == me || peer != welcome.host {
                            continue;
                        }
                        match assembler.push(peer, &payload) {
                            Ok(Some(done)) => {
                                let _ = unpack_q.send(done);
                            }
                            Ok(None) => {
                                // A world takes long on a slow connection: the
                                // game must not ask for it again meanwhile.
                                if told_coming.is_none_or(|t: Instant| t.elapsed() >= Duration::from_secs(1)) {
                                    told_coming = Some(Instant::now());
                                    system(to_game, json!({ "t": "coming" }));
                                }
                            }
                            Err(e) => log!("dropped a file transfer from player {peer}: {e}"),
                        }
                    }
                    Frame::Msg { peer, kind, payload } => {
                        // Never hand the game something that is not JSON: one
                        // bad message would poison the whole batch it rides in.
                        if serde_json::from_slice::<&serde_json::value::RawValue>(&payload).is_ok() {
                            let json = String::from_utf8(payload).unwrap_or_default();
                            let _ = to_game.send(ToGame::Msg { from: peer as i32, unreliable: kind == MsgKind::Unreliable, json });
                        }
                    }
                    Frame::PeerJoined(p) => {
                        peer_count += 1;
                        log!("{} joined (player {})", p.name, p.id);
                        system(to_game, json!({ "t": "join", "id": p.id, "name": p.name }));
                        status(to_game, connected_state, format!("{peer_count} player(s) online"));
                    }
                    Frame::PeerLeft { id } => {
                        peer_count = peer_count.saturating_sub(1).max(1);
                        log!("player {id} left");
                        assembler.forget(id);
                        system(to_game, json!({ "t": "leave", "id": id }));
                        status(to_game, connected_state, format!("{peer_count} player(s) online"));
                    }
                    Frame::Stats { pings } => {
                        // Round trip to another player: our leg to the hub plus theirs.
                        let own = pings.iter().find(|p| p.id == me).map(|p| p.ms).unwrap_or(rtt_ms);
                        let list: Vec<_> = pings.iter().filter(|p| p.id != me)
                            .map(|p| json!({ "id": p.id, "ms": p.ms + own })).collect();
                        let _ = to_game.send(ToGame::Msg { from: -1, unreliable: true, json: json!({ "t": "stat", "pings": list }).to_string() });
                    }
                    Frame::Pong { t } => {
                        let now = started.elapsed().as_millis() as u64;
                        rtt_ms = now.saturating_sub(t).min(60_000) as u32;
                    }
                    Frame::Bye { reason } => break Ended::Lost(reason),
                    _ => {}
                }
            }
            res = async { udp.as_ref().unwrap().recv(&mut udp_buf).await }, if udp.is_some() => {
                let Ok(n) = res else { continue };
                let Some(pkt) = parse_udp(&udp_buf[..n]) else { continue };
                if pkt.token != welcome.udp_token { continue; }
                match pkt.kind {
                    UDP_ACK => {
                        // The hub sends TCP until told it is heard: tell it at once.
                        if !udp_ok(udp_acked) {
                            let _ = udp.as_ref().unwrap().try_send(&udp_hello(true));
                        }
                        udp_acked = Some(Instant::now());
                    }
                    UDP_MSG if pkt.body.len() > 1 => {
                        udp_acked = Some(Instant::now());
                        let payload = &pkt.body[1..];
                        if serde_json::from_slice::<&serde_json::value::RawValue>(payload).is_ok() {
                            let _ = to_game.send(ToGame::Msg {
                                from: pkt.body[0] as i32,
                                unreliable: true,
                                json: String::from_utf8_lossy(payload).into_owned(),
                            });
                        }
                    }
                    _ => {}
                }
            }
            msg = from_bridge.recv() => {
                match msg {
                    None => break Ended::Stop,
                    Some(ToNet::Game(g)) => {
                        let same = g.as_ref().map(|g| g.sid == info.sid && g.ready && g.dir == info.dir).unwrap_or(false);
                        if !same { break Ended::Game(g); }
                    }
                    Some(ToNet::Control(c)) if is_aside(&c) => do_aside(published, &c),
                    Some(ToNet::Control(c)) => {
                        // Re-selecting what is already running changes nothing.
                        let wanted = desired_from(&c);
                        let same = match (&wanted, current) {
                            (Desired::Host { relay: None, .. }, "host") => true,
                            (Desired::Host { relay: Some(r), .. }, "host-relay") => *r == cfg.hub_addr,
                            (Desired::Join { addr }, "join") => *addr == cfg.hub_addr,
                            _ => false,
                        } && Some(c.password.clone()).filter(|p| !p.is_empty()) == cfg.password;
                        if !same { break Ended::Control(c); }
                        if c.mode == "host" { crate::steam::hosting(c.nonce, c.access == "invite"); }
                    }
                    Some(ToNet::Out(OutMsg::Peer { json, .. })) if json.len() + 64 > MAX_FRAME => {
                        // The hub ends a connection that sends a frame this long: drop the message instead.
                        log!("dropped a game message of {} bytes: too large to send", json.len());
                    }
                    Some(ToNet::Out(OutMsg::Peer { to, unreliable, json })) => {
                        if unreliable && udp_ok(udp_acked) && json.len() <= MAX_DATAGRAM_PAYLOAD {
                            let pkt = udp_packet(welcome.udp_token, UDP_MSG, Some(to), json.as_bytes());
                            let _ = udp.as_ref().unwrap().try_send(&pkt);
                        } else {
                            let kind = if unreliable { MsgKind::Unreliable } else { MsgKind::Msg };
                            let frame = Frame::Msg { peer: to, kind, payload: json.into_bytes() }.encode();
                            if unreliable {
                                // Droppable traffic must never block the loop.
                                let _ = tx.try_send(frame);
                            } else if tx.send(frame).await.is_err() {
                                break Ended::Lost("connection to the host was lost".into());
                            }
                        }
                    }
                    Some(ToNet::Out(OutMsg::Link(req))) => {
                        if req.get("t").and_then(|t| t.as_str()) == Some("blob") {
                            blob_id = blob_id.wrapping_add(1);
                            let _ = blob_q.send((req, blob_id));
                        }
                    }
                }
            }
            _ = tick.tick() => {
                ticks += 1;
                players.store(peer_count as u32, std::sync::atomic::Ordering::Relaxed);
                if last_frame.elapsed() > SILENCE_LIMIT {
                    break Ended::Lost("the host stopped responding".into());
                }
                if let Some(udp) = &udp {
                    let _ = udp.try_send(&udp_hello(udp_ok(udp_acked)));
                }
                if ticks.is_multiple_of(2) {
                    let ping = Frame::Ping { t: started.elapsed().as_millis() as u64, rtt_ms }.encode();
                    if tx.try_send(ping).is_err() && tx.is_closed() {
                        break Ended::Lost("connection to the host was lost".into());
                    }
                }
            }
        }
    };
    drop(tx);
    if let Some(beacon) = beacon {
        beacon.abort();
    }
    blob_sender.abort();
    // The player left: what the game said last (its bag, its gold) still goes out.
    let mut writer = writer;
    if matches!(ended, Ended::Control(_) | Ended::Game(_) | Ended::Stop) {
        let _ = tokio::time::timeout(Duration::from_secs(1), &mut writer).await;
    }
    writer.abort();
    reader.abort();
    drop(unpack_q);
    // Remove received files the game never picked up.
    if let Ok(written) = unpacker.await {
        for path in written {
            let _ = std::fs::remove_file(path);
        }
    }
    ended
}

/// Queue a file for sending. A newer world for a player whose older one is still
/// waiting takes its place: on a slow line the copies would pile up otherwise.
fn queue_transfer(
    dir: &std::path::Path,
    waiting: &mut VecDeque<(serde_json::Value, u32)>,
    next: (serde_json::Value, u32),
) {
    let same = |a: &serde_json::Value, b: &serde_json::Value| {
        a.get("to") == b.get("to") && a.get("kind") == b.get("kind")
    };
    match waiting.iter_mut().find(|w| same(&w.0, &next.0)) {
        Some(old) => {
            if let Some(file) = old.0.get("file").and_then(|f| f.as_str()) {
                if file.starts_with("blob_out_") && !file.contains(['/', '\\']) {
                    let _ = std::fs::remove_file(dir.join(file));
                }
            }
            *old = next;
        }
        None => waiting.push_back(next),
    }
}

#[cfg(test)]
mod transfer_tests {
    use super::queue_transfer;
    use serde_json::json;
    use std::collections::VecDeque;

    #[test]
    fn a_newer_world_replaces_the_one_that_waits() {
        let dir = std::env::temp_dir().join(format!("mt-queue-{}", std::process::id()));
        std::fs::create_dir_all(&dir).unwrap();
        std::fs::write(dir.join("blob_out_1_world.json"), "x").unwrap();
        let mut q = VecDeque::new();
        let req = |to: i32, kind: &str, n: u32| {
            (
                json!({"to": to, "kind": kind, "file": format!("blob_out_{n}_{kind}.json")}),
                n,
            )
        };
        queue_transfer(&dir, &mut q, req(1, "world", 1));
        queue_transfer(&dir, &mut q, req(2, "world", 2));
        queue_transfer(&dir, &mut q, req(1, "terrain", 3));
        queue_transfer(&dir, &mut q, req(1, "world", 4));
        assert_eq!(q.iter().map(|w| w.1).collect::<Vec<_>>(), vec![4, 2, 3]);
        assert!(!dir.join("blob_out_1_world.json").exists());
        let _ = std::fs::remove_dir_all(&dir);
    }
}

#[cfg(test)]
mod fatal_tests {
    use super::is_fatal_refusal;

    #[test]
    fn fatal_refusals_are_not_retried() {
        assert!(is_fatal_refusal("wrong password"));
        assert!(is_fatal_refusal("the session is full"));
        assert!(is_fatal_refusal("mod version mismatch (x)"));
        assert!(!is_fatal_refusal("connection lost"));
    }
}

#[cfg(test)]
mod seat_tests {
    use super::{is_fatal_refusal, Desired, Instant, Seat, SEAT_WAIT, SEAT_WAITING};
    use std::time::Duration;

    #[test]
    fn a_full_answer_is_waited_out_only_for_a_while() {
        let mut seat = Seat {
            desired: Desired::Off,
            sid: String::new(),
            full_since: None,
        };
        let start = Instant::now();
        assert!(!seat.waits_out("wrong password", start));
        assert!(seat.waits_out("the session is full", start));
        let almost = start + SEAT_WAIT - Duration::from_secs(1);
        assert!(seat.waits_out("the session is full", almost));
        assert!(!seat.waits_out("the session is full", start + SEAT_WAIT));
        // What the game reads meanwhile must not send the player away.
        assert!(!is_fatal_refusal(SEAT_WAITING));
    }
}

#[cfg(test)]
mod addr_tests {
    use super::{with_default_port, DEFAULT_PORT};

    #[test]
    fn default_port_is_added_where_missing() {
        assert_eq!(with_default_port("host"), format!("host:{DEFAULT_PORT}"));
        assert_eq!(with_default_port("host:9000"), "host:9000");
        assert_eq!(
            with_default_port("10.0.0.2"),
            format!("10.0.0.2:{DEFAULT_PORT}")
        );
        assert_eq!(
            with_default_port("fe80::1"),
            format!("[fe80::1]:{DEFAULT_PORT}")
        );
        assert_eq!(with_default_port("[fe80::1]:9000"), "[fe80::1]:9000");
        assert_eq!(
            with_default_port("[fe80::1]"),
            format!("[fe80::1]:{DEFAULT_PORT}")
        );
    }
}
