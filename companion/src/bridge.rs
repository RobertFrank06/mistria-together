//! The file bridge between the companion and the game.
//!
//! The game's scripting runtime cannot open sockets, but it can read and
//! write files in its save directory. Both sides exchange numbered JSON
//! batches there (see `MtIpc.gml` for the game half):
//!
//! ```text
//! game.json                  game heartbeat + identity     (game writes)
//! link.json                  companion heartbeat + status  (companion writes)
//! friends.json               every Steam friend, for invitations  (companion writes)
//! g_<sid>_<epoch>_<n>.json   batch, game -> companion
//! l_<epoch>_<sid>_<n>.json   batch, companion -> game
//! ```
//!
//! Every file is written under a temporary name and renamed into place, and
//! batches are consumed strictly in order, so nothing is torn, lost or
//! reordered. Runs on its own thread with plain blocking IO.

use crate::log;
use crate::proto::Info;
use crate::proto::{TO_ALL, TO_HOST};
use serde::Deserialize;
use serde_json::value::RawValue;
use std::fs;
use std::path::{Path, PathBuf};
use std::sync::atomic::{AtomicBool, Ordering};
use std::sync::mpsc::{Receiver, TryRecvError};
use std::sync::Arc;
use std::time::{Duration, Instant};
use tokio::sync::mpsc::UnboundedSender;

/// What the bridge knows about the running game.
#[derive(Debug, Clone, PartialEq)]
pub struct GameInfo {
    pub dir: PathBuf,
    pub sid: String,
    /// A save is loaded and the player is in the world.
    pub ready: bool,
    pub name: String,
    pub proto: u32,
    pub mod_version: String,
    /// The loaded farm's game identifier and name (empty until a save loads).
    pub farm_id: String,
    pub farm_name: String,
}

#[derive(Debug)]
pub enum OutMsg {
    /// A message for other players. `to` is a wire address.
    Peer {
        to: u8,
        unreliable: bool,
        json: String,
    },
    /// A request to the companion itself (file transfers).
    Link(serde_json::Value),
}

/// What the player asked for in the in-game menu (`control.json`).
#[derive(Debug, Clone, PartialEq, Default, Deserialize)]
pub struct Control {
    #[serde(default)]
    pub seq: f64,
    /// "off", "host" or "join"; "query", "invite" and "access" ask for something
    /// beside the session.
    #[serde(default)]
    pub mode: String,
    #[serde(default)]
    pub addr: String,
    #[serde(default)]
    pub port: f64,
    #[serde(default)]
    pub password: String,
    /// With mode "host": host through this relay server instead of from
    /// this machine ("" = host here).
    #[serde(default)]
    pub relay: String,
    /// With mode "host", or alone with mode "access": "invite" lets only invited
    /// Steam friends in; anything else, every friend.
    #[serde(default)]
    pub access: String,
    /// With mode "query": echoed with the answer, so the game can tell it from
    /// the answer to an earlier question.
    #[serde(default)]
    pub nonce: f64,
    /// With what is asked beside the session: the session chosen before it, which it
    /// took the place of in the file.
    #[serde(default)]
    pub session: Option<Box<Control>>,
}

/// What a new companion does with a file it finds: not what was asked beside the
/// session a while ago, but the session.
fn found(control: Control) -> Control {
    match control.session {
        Some(session) => *session,
        None => control,
    }
}

#[derive(Debug)]
pub enum ToNet {
    /// The paired game changed (started, loaded a save, went away).
    Game(Option<GameInfo>),
    Out(OutMsg),
    Control(Control),
}

/// A session found on the local network.
#[derive(Debug, Clone, PartialEq, serde::Serialize)]
pub struct LanGame {
    pub name: String,
    pub addr: String,
    pub players: u32,
    pub locked: bool,
    pub farm_id: String,
    pub farm: String,
}

/// State the network side publishes for the game's menu (via `link.json`).
#[derive(Debug, Default)]
pub struct Published {
    pub mode: String,
    pub addr: String,
    pub lan: Vec<LanGame>,
    /// Answer to the last `query` control: the farm at `info_addr`, or why not.
    pub info: Option<Info>,
    pub info_addr: String,
    pub info_nonce: f64,
    pub info_error: String,
    pub steam: SteamView,
}

/// What the game's menu needs to know about Steam.
#[derive(Debug, Clone, Default)]
pub struct SteamView {
    pub on: bool,
    pub friends: Vec<crate::steam::Friend>,
    /// The last farm the player chose to join in Steam itself, and how many
    /// times that has happened (0 = never).
    pub join: String,
    pub join_n: u32,
}

impl SteamView {
    /// In link.json, which the game reads all the time: only the friends in the game.
    fn json(&self) -> serde_json::Value {
        serde_json::json!({
            "on": self.on,
            "friends": self.list(false),
            "join": self.join,
            "join_n": self.join_n,
        })
    }

    fn list(&self, all: bool) -> Vec<serde_json::Value> {
        self.friends
            .iter()
            .filter(|f| all || f.playing || f.farm.is_some())
            .map(|f| {
                serde_json::json!({
                    "addr": crate::steam::address(f.id),
                    "name": f.name,
                    "playing": f.playing,
                    "online": f.online,
                    "farm": f.farm,
                    "locked": f.locked,
                })
            })
            .collect()
    }
}

pub type SharedPublished = Arc<std::sync::Mutex<Published>>;

#[derive(Debug)]
pub enum ToGame {
    /// `from` is a peer id, or -1 for messages produced by the companion.
    Msg {
        from: i32,
        unreliable: bool,
        json: String,
    },
    Status {
        state: String,
        detail: String,
    },
}

#[derive(Deserialize)]
struct GameFile {
    #[serde(default)]
    proto: u32,
    #[serde(default)]
    ver: String,
    sid: String,
    #[serde(default)]
    hb: f64,
    #[serde(default)]
    ready: bool,
    #[serde(default)]
    name: String,
    #[serde(default)]
    farm_id: String,
    #[serde(default)]
    farm: String,
}

#[derive(Deserialize)]
struct OutBatch<'a> {
    #[serde(borrow)]
    m: Vec<OutEntry<'a>>,
}

#[derive(Deserialize)]
struct OutEntry<'a> {
    to: i64,
    #[serde(default)]
    u: u8,
    #[serde(borrow)]
    d: &'a RawValue,
}

/// Long, because a game frozen by a disk stall or a dragged window title is not
/// gone, and dropping a host drops every guest. Quitting to the title is told
/// by the game (`ready`); only a crash takes this long to notice.
const GAME_TIMEOUT: Duration = Duration::from_secs(15);
const SCAN_INTERVAL: Duration = Duration::from_millis(100);
const LINK_INTERVAL: Duration = Duration::from_millis(250);
const FLUSH_INTERVAL: Duration = Duration::from_millis(8);
const LOOP_SLEEP: Duration = Duration::from_millis(3);
const IDLE_SLEEP: Duration = Duration::from_millis(100);
/// How long after the last sign of a game we keep publishing our status.
const ACTIVE_WINDOW: Duration = Duration::from_secs(900);
/// Unread batches the game may have before we start holding messages back.
const MAX_BACKLOG: u64 = 40;
/// How often a full backlog is searched for batches read past a leftover.
const PROBE_INTERVAL: Duration = Duration::from_millis(100);

struct Candidate {
    dir: PathBuf,
    last_hb: f64,
    last_sid: String,
    last_change: Option<Instant>,
    seen: bool,
    info: Option<GameInfo>,
    /// Our lock on the folder; without it the folder is not touched.
    lock: Option<std::fs::File>,
    /// Another companion holds it (logged once).
    held: bool,
}

impl Candidate {
    fn new(dir: PathBuf) -> Candidate {
        Candidate {
            dir,
            last_hb: -1.0,
            last_sid: String::new(),
            last_change: None,
            seen: false,
            info: None,
            lock: None,
            held: false,
        }
    }

    /// Lock the folder once it exists. True while it is ours.
    fn claim(&mut self) -> bool {
        if self.lock.is_none() {
            match crate::lock_dir(&self.dir) {
                Ok(lock) => self.lock = lock,
                Err(e) => {
                    if !self.held {
                        log!("not watching {}: {e}", self.dir.display());
                    }
                    self.held = true;
                }
            }
        }
        self.lock.is_some()
    }
}

struct Paired {
    info: GameInfo,
    out_seq: u64,   // next g_ batch to read
    in_seq: u64,    // next l_ batch to write
    in_oldest: u64, // oldest l_ batch the game may not have read yet
    probed: Option<Instant>,
}

pub struct Bridge {
    candidates: Vec<Candidate>,
    epoch: String,
    hb: u64,
    paired: Option<Paired>,
    pending: Vec<(i32, bool, String)>,
    state: String,
    detail: String,
    to_net: UnboundedSender<ToNet>,
    from_net: Receiver<ToGame>,
    stop: Arc<AtomicBool>,
    published: SharedPublished,
    /// Raw text of the last control file seen, per candidate.
    control_seen: Vec<Option<String>>,
    /// Obey a control file that already exists at startup (background mode).
    adopt_control: bool,
    /// When a game last showed any sign of life in a candidate directory.
    active_until: Option<Instant>,
    link_written: bool,
    friends_written: String,
    /// Addresses other players can use to join (shown in the game while hosting).
    host_addrs: Vec<String>,
    host_addrs_at: Option<Instant>,
    /// Look for new game data folders while no game is paired (auto-detection
    /// only); the value is the `--instance` name.
    rescan: Option<Option<String>>,
    last_rescan: Instant,
}

fn write_atomic(dir: &Path, name: &str, bytes: &[u8]) -> std::io::Result<()> {
    // One temp file per destination: the report thread writes into the same
    // folder as the bridge (V6).
    let tmp = dir.join(format!("{name}.tmp"));
    fs::write(&tmp, bytes)?;
    let dest = dir.join(name);
    match fs::rename(&tmp, &dest) {
        Ok(()) => Ok(()),
        Err(_) => {
            // Windows refuses to replace a file another process has open;
            // the reader is done within microseconds, so retry briefly.
            for _ in 0..20 {
                std::thread::sleep(Duration::from_millis(2));
                if fs::rename(&tmp, &dest).is_ok() {
                    return Ok(());
                }
            }
            fs::rename(&tmp, &dest)
        }
    }
}

fn read_with_retry(path: &Path) -> Option<Vec<u8>> {
    for _ in 0..10 {
        match fs::read(path) {
            Ok(b) => return Some(b),
            Err(e) if e.kind() == std::io::ErrorKind::NotFound => return None,
            Err(_) => std::thread::sleep(Duration::from_millis(2)),
        }
    }
    None
}

pub fn new_epoch() -> String {
    use std::collections::hash_map::RandomState;
    use std::hash::{BuildHasher, Hasher};
    let mut h = RandomState::new().build_hasher();
    h.write_u32(std::process::id());
    format!("{:010x}", h.finish() & 0xff_ffff_ffff)
}

impl Bridge {
    /// `ipc_dirs` are the places a game might be exchanging files in (one per
    /// save-data location that exists on this machine).
    pub fn new(
        ipc_dirs: Vec<PathBuf>,
        to_net: UnboundedSender<ToNet>,
        from_net: Receiver<ToGame>,
        stop: Arc<AtomicBool>,
        published: SharedPublished,
        adopt_control: bool,
    ) -> Bridge {
        let count = ipc_dirs.len();
        Bridge {
            candidates: ipc_dirs.into_iter().map(Candidate::new).collect(),
            epoch: new_epoch(),
            hb: 0,
            paired: None,
            pending: Vec::new(),
            state: "idle".into(),
            detail: "starting".into(),
            to_net,
            from_net,
            stop,
            published,
            control_seen: vec![None; count],
            adopt_control,
            active_until: None,
            link_written: false,
            friends_written: String::new(),
            host_addrs: Vec::new(),
            host_addrs_at: None,
            rescan: None,
            last_rescan: Instant::now(),
        }
    }

    /// Hand over the locks taken at start, one per folder.
    pub(crate) fn with_locks(mut self, locks: Vec<Option<std::fs::File>>) -> Bridge {
        for (c, lock) in self.candidates.iter_mut().zip(locks) {
            c.lock = lock;
        }
        self
    }

    /// Enable re-scanning for game folders that appear after start.
    pub fn with_rescan(mut self, instance: Option<Option<String>>) -> Bridge {
        self.rescan = instance;
        self
    }

    /// A game installed or first started after the companion began has its data
    /// folder created later (or a beta sub-folder appears): pick it up.
    fn rescan_dirs(&mut self) {
        let Some(instance) = self.rescan.clone() else {
            return;
        };
        if self.paired.is_some() || self.last_rescan.elapsed() < Duration::from_secs(5) {
            return;
        }
        self.last_rescan = Instant::now();
        for dir in crate::paths::ipc_dirs(None, instance.as_deref()) {
            if !dir.is_dir() || self.candidates.iter().any(|c| c.dir == dir) {
                continue;
            }
            log!("also watching {}", dir.display());
            self.candidates.push(Candidate::new(dir));
            self.control_seen.push(None);
        }
    }

    pub fn run(mut self) {
        let mut last_scan = Instant::now() - SCAN_INTERVAL;
        let mut last_link = Instant::now() - LINK_INTERVAL;
        let mut last_flush = Instant::now();
        let mut first = true;
        self.clean_all();
        while !self.stop.load(Ordering::Relaxed) {
            let now = Instant::now();
            // Before the game's state and the menu's choice: a player who leaves has
            // written its last messages first.
            self.read_outbound();
            if now.duration_since(last_scan) >= SCAN_INTERVAL {
                last_scan = now;
                self.rescan_dirs();
                self.scan();
                self.read_control(first);
                first = false;
            }
            if !self.drain_from_net() {
                break;
            }
            // A lone message goes at once; only a burst waits to share a file.
            if !self.pending.is_empty() && now.duration_since(last_flush) >= FLUSH_INTERVAL {
                last_flush = now;
                self.flush_inbound();
            }
            // Only talk to the disk while a game is around: this program may
            // sit in the background for days without one.
            let active =
                self.paired.is_some() || self.active_until.map(|t| now < t).unwrap_or(false);
            if active {
                if now.duration_since(last_link) >= LINK_INTERVAL {
                    last_link = now;
                    self.write_link();
                }
            } else if self.link_written {
                self.remove_link();
            }
            std::thread::sleep(if self.paired.is_some() {
                LOOP_SLEEP
            } else {
                IDLE_SLEEP
            });
        }
        // Tell the game we are gone instead of letting the heartbeat time out.
        self.remove_link();
    }

    fn remove_link(&mut self) {
        for c in self.candidates.iter().filter(|c| c.lock.is_some()) {
            let _ = fs::remove_file(c.dir.join("link.json"));
            let _ = fs::remove_file(c.dir.join("friends.json"));
        }
        self.link_written = false;
    }

    /// The in-game menu writes `control.json`; it works on the title screen
    /// too, where the game sends no heartbeat.
    fn read_control(&mut self, first: bool) {
        for (i, c) in self.candidates.iter_mut().enumerate() {
            if !c.claim() {
                continue;
            }
            let path = c.dir.join("control.json");
            let Some(bytes) = read_with_retry(&path) else {
                continue;
            };
            let text = String::from_utf8_lossy(&bytes).into_owned();
            if self.control_seen[i].as_deref() == Some(text.as_str()) {
                continue;
            }
            // The choice an earlier game left behind counts only once a game is
            // there: nobody hosts because the computer was switched on.
            if self.control_seen[i].is_none() && self.adopt_control && c.info.is_none() {
                self.active_until
                    .get_or_insert_with(|| Instant::now() + ACTIVE_WINDOW);
                continue;
            }
            let earlier = self.control_seen[i].is_none() && self.adopt_control;
            self.control_seen[i] = Some(text.clone());
            self.active_until = Some(Instant::now() + ACTIVE_WINDOW);
            if first && !self.adopt_control {
                continue;
            }
            if let Ok(control) = serde_json::from_str::<Control>(&text) {
                let control = if earlier { found(control) } else { control };
                let _ = self.to_net.send(ToNet::Control(control));
            }
        }
    }

    /// Remove batches left over from an earlier run.
    fn clean_all(&mut self) {
        for c in &mut self.candidates {
            if c.claim() {
                Self::clean_dir(&c.dir);
            }
        }
    }

    fn clean_dir(dir: &Path) {
        let Ok(entries) = fs::read_dir(dir) else {
            return;
        };
        for entry in entries.flatten() {
            let name = entry.file_name();
            let name = name.to_string_lossy();
            let stale = (name.starts_with("g_") || name.starts_with("l_"))
                && name.ends_with(".json")
                || name.starts_with("blob_in_")
                || name.starts_with("blob_out_")
                || name.starts_with("blob_") && name.ends_with(".tmp")
                || name.starts_with("l_") && name.ends_with(".json.tmp")
                || ["link.tmp", "link.json.tmp", "report.json.tmp"].contains(&name.as_ref());
            if stale {
                let _ = fs::remove_file(entry.path());
            }
        }
    }

    fn scan(&mut self) {
        self.scan_at(Instant::now());
    }

    fn scan_at(&mut self, now: Instant) {
        for c in &mut self.candidates {
            if !c.claim() {
                continue;
            }
            let parsed = read_with_retry(&c.dir.join("game.json"))
                .and_then(|b| serde_json::from_slice::<GameFile>(&b).ok());
            let Some(g) = parsed else {
                continue;
            };
            if g.hb != c.last_hb || g.sid != c.last_sid {
                // The first sighting of an old file is not proof of life: the
                // heartbeat has to move while we watch.
                if c.seen {
                    c.last_change = Some(now);
                    self.active_until = Some(now + ACTIVE_WINDOW);
                }
                c.last_hb = g.hb;
                c.last_sid = g.sid.clone();
            }
            c.seen = true;
            let alive = c
                .last_change
                .map(|t| now.duration_since(t) < GAME_TIMEOUT)
                .unwrap_or(false);
            c.info = alive.then(|| GameInfo {
                dir: c.dir.clone(),
                sid: g.sid,
                ready: g.ready,
                name: g.name,
                proto: g.proto,
                mod_version: g.ver,
                farm_id: g.farm_id,
                farm_name: g.farm,
            });
        }

        let current = self.paired.as_ref().map(|p| p.info.dir.clone());
        let chosen = self
            .candidates
            .iter()
            .filter(|c| c.info.is_some())
            .max_by_key(|c| (Some(&c.dir) == current.as_ref(), c.last_change))
            .and_then(|c| c.info.clone());

        match (&mut self.paired, chosen) {
            (Some(p), Some(info)) if p.info.dir == info.dir && p.info.sid == info.sid => {
                if p.info != info {
                    p.info = info.clone();
                    let _ = self.to_net.send(ToNet::Game(Some(info)));
                }
            }
            (_, Some(info)) => {
                log!(
                    "game found ({}) in {}",
                    if info.name.is_empty() {
                        "on the title screen"
                    } else {
                        &info.name
                    },
                    info.dir.display()
                );
                Self::clean_dir(&info.dir);
                self.pending.clear();
                // A new pairing restarts both message counters. The mod only
                // restarts its own when the epoch it reads in link.json changes,
                // so every pairing gets a new epoch (a game that stayed at the
                // title long enough to be dropped must not keep counting).
                self.epoch = new_epoch();
                self.paired = Some(Paired {
                    info: info.clone(),
                    out_seq: 0,
                    in_seq: 0,
                    in_oldest: 0,
                    probed: None,
                });
                let _ = self.to_net.send(ToNet::Game(Some(info)));
            }
            (Some(_), None) => {
                log!("game went away");
                self.paired = None;
                self.pending.clear();
                let _ = self.to_net.send(ToNet::Game(None));
            }
            (None, None) => {}
        }
    }

    fn read_outbound(&mut self) {
        let Some(p) = &mut self.paired else { return };
        let mut broken = false;
        for _ in 0..32 {
            let path = p.info.dir.join(format!(
                "g_{}_{}_{}.json",
                p.info.sid, self.epoch, p.out_seq
            ));
            let Some(bytes) = read_with_retry(&path) else {
                break;
            };
            let _ = fs::remove_file(&path);
            p.out_seq += 1;
            let batch: OutBatch = match serde_json::from_slice(&bytes) {
                Ok(b) => b,
                Err(e) => {
                    // Its messages are gone: carrying on would leave a gap.
                    log!("unreadable batch from the game, restarting the session: {e}");
                    broken = true;
                    break;
                }
            };
            for entry in batch.m {
                let msg = match entry.to {
                    -1 => OutMsg::Peer {
                        to: TO_ALL,
                        unreliable: entry.u == 1,
                        json: entry.d.get().to_owned(),
                    },
                    -2 => OutMsg::Peer {
                        to: TO_HOST,
                        unreliable: entry.u == 1,
                        json: entry.d.get().to_owned(),
                    },
                    -3 => match serde_json::from_str::<serde_json::Value>(entry.d.get()) {
                        Ok(v) => OutMsg::Link(v),
                        Err(_) => continue,
                    },
                    id @ 1..=253 => OutMsg::Peer {
                        to: id as u8,
                        unreliable: entry.u == 1,
                        json: entry.d.get().to_owned(),
                    },
                    _ => continue,
                };
                let _ = self.to_net.send(ToNet::Out(msg));
            }
        }
        if broken {
            // The next scan pairs again under a new epoch; the game sees that
            // and rejoins from a fresh snapshot.
            self.paired = None;
            self.pending.clear();
            let _ = self.to_net.send(ToNet::Game(None));
        }
    }

    /// Returns false when the network side is gone and the bridge should stop.
    fn drain_from_net(&mut self) -> bool {
        loop {
            match self.from_net.try_recv() {
                Ok(ToGame::Msg {
                    from,
                    unreliable,
                    json,
                }) => {
                    if self.paired.is_some() {
                        self.pending.push((from, unreliable, json));
                    }
                }
                Ok(ToGame::Status { state, detail }) => {
                    if self.state != state || self.detail != detail {
                        log!("{state}: {detail}");
                    }
                    self.state = state;
                    self.detail = detail;
                }
                Err(TryRecvError::Empty) => return true,
                Err(TryRecvError::Disconnected) => return false,
            }
        }
    }

    fn flush_inbound(&mut self) {
        let Some(p) = &mut self.paired else { return };
        if self.pending.is_empty() {
            return;
        }
        let name = |seq: u64| format!("l_{}_{}_{}.json", self.epoch, p.info.sid, seq);
        while p.in_oldest < p.in_seq && !p.info.dir.join(name(p.in_oldest)).exists() {
            p.in_oldest += 1;
        }
        // The game may fail to delete a batch it has read (antivirus on
        // Windows). It reads in order, so when a later one is gone, everything
        // before that was read too.
        if p.in_seq - p.in_oldest >= MAX_BACKLOG
            && p.probed.is_none_or(|t| t.elapsed() >= PROBE_INTERVAL)
        {
            p.probed = Some(Instant::now());
            let gone = (p.in_oldest + 1..p.in_seq)
                .rev()
                .find(|&n| !p.info.dir.join(name(n)).exists());
            if let Some(gone) = gone {
                for n in p.in_oldest..gone {
                    let _ = fs::remove_file(p.info.dir.join(name(n)));
                }
                p.in_oldest = gone + 1;
            }
        }
        if p.in_seq - p.in_oldest >= MAX_BACKLOG {
            // The game is not reading (loading screen, hitch). Keep reliable
            // messages, and only the newest unreliable one per sender.
            let mut seen = std::collections::HashSet::new();
            let mut kept: Vec<(i32, bool, String)> = Vec::with_capacity(self.pending.len());
            for msg in self.pending.drain(..).rev() {
                if !msg.1 || seen.insert(msg.0) {
                    kept.push(msg);
                }
            }
            kept.reverse();
            self.pending = kept;
            return;
        }
        let mut text =
            String::with_capacity(64 + self.pending.iter().map(|m| m.2.len() + 16).sum::<usize>());
        text.push_str("{\"m\":[");
        for (i, (from, _, json)) in self.pending.iter().enumerate() {
            if i > 0 {
                text.push(',');
            }
            text.push_str("{\"f\":");
            text.push_str(&from.to_string());
            text.push_str(",\"d\":");
            text.push_str(json);
            text.push('}');
        }
        text.push_str("]}");
        match write_atomic(&p.info.dir, &name(p.in_seq), text.as_bytes()) {
            Ok(()) => {
                p.in_seq += 1;
                self.pending.clear();
            }
            Err(e) => log!("could not write to {}: {e}", p.info.dir.display()),
        }
    }

    fn write_link(&mut self) {
        self.hb += 1;
        let (hosting, relay) = {
            let p = self.published.lock().unwrap();
            (p.mode == "host", p.addr.clone())
        };
        if !hosting {
            self.host_addrs.clear();
            self.host_addrs_at = None;
        } else if self
            .host_addrs_at
            .map(|t| t.elapsed() > Duration::from_secs(5))
            .unwrap_or(true)
        {
            // Through a relay, the farm is at the relay's address, not here.
            self.host_addrs = if relay.is_empty() {
                host_addresses()
            } else {
                vec![format!("{relay} (relay)")]
            };
            self.host_addrs_at = Some(Instant::now());
        }
        let friends = {
            let p = self.published.lock().unwrap();
            serde_json::Value::from(p.steam.list(true)).to_string()
        };
        let news = friends != self.friends_written;
        let body = {
            let p = self.published.lock().unwrap();
            serde_json::json!({
                "epoch": self.epoch,
                "hb": self.hb,
                "state": self.state,
                "detail": self.detail,
                "mode": p.mode,
                "addr": p.addr,
                "hosts": self.host_addrs,
                "lan": p.lan,
                "info": p.info,
                "info_addr": p.info_addr,
                "info_nonce": p.info_nonce,
                "info_error": p.info_error,
                "steam": p.steam.json(),
                "update": crate::update::shown().unwrap_or_default(),
                "update_by_hand": crate::update::shown_by_hand().unwrap_or_default(),
            })
            .to_string()
        };
        self.link_written = true;
        for c in &mut self.candidates {
            // Only where the mod has been (or the game data dir exists): never
            // create save directories for a game that is not installed here.
            if (c.dir.exists()
                || c.dir
                    .parent()
                    .and_then(|p| p.parent())
                    .and_then(|p| p.parent())
                    .map(|p| p.exists())
                    .unwrap_or(false))
                && fs::create_dir_all(&c.dir).is_ok()
                && c.claim()
            {
                let _ = write_atomic(&c.dir, "link.json", body.as_bytes());
                // Everybody, for the page that invites: only when it changed.
                if news || !c.dir.join("friends.json").exists() {
                    let _ = write_atomic(&c.dir, "friends.json", friends.as_bytes());
                }
            }
        }
        self.friends_written = friends;
    }
}

/// The local address the OS would use to reach `probe` (no packet is sent).
fn local_addr_towards(probe: &str) -> Option<std::net::IpAddr> {
    let socket = std::net::UdpSocket::bind("0.0.0.0:0").ok()?;
    socket.connect(probe).ok()?;
    socket
        .local_addr()
        .ok()
        .map(|a| a.ip())
        .filter(|ip| !ip.is_unspecified() && !ip.is_loopback())
}

/// This computer's address in a VPN whose addresses all start with `octet`.
fn vpn_addr(octet: u8) -> Option<std::net::IpAddr> {
    local_addr_towards(&format!("{octet}.0.0.1:9"))
        .filter(|ip| matches!(ip, std::net::IpAddr::V4(v4) if v4.octets()[0] == octet))
}

/// Addresses other players can try: VPNs first, then the local network.
pub fn host_addresses() -> Vec<String> {
    let tail = local_addr_towards("100.100.100.100:9").filter(|ip| match ip {
        std::net::IpAddr::V4(v4) => v4.octets()[0] == 100 && (64..128).contains(&v4.octets()[1]),
        _ => false,
    });
    let hamachi = vpn_addr(25);
    let radmin = vpn_addr(26);
    let lan = local_addr_towards("192.0.2.1:9");
    let mut out = Vec::new();
    if let Some(ip) = tail {
        out.push(format!("{ip} (Tailscale)"));
    }
    if let Some(ip) = hamachi {
        out.push(format!("{ip} (Hamachi)"));
    }
    if let Some(ip) = radmin {
        out.push(format!("{ip} (Radmin VPN)"));
    }
    if let Some(ip) = lan.filter(|ip| ![tail, hamachi, radmin].contains(&Some(*ip))) {
        out.push(format!("{ip} (same network)"));
    }
    out
}

#[cfg(test)]
mod tests {
    use super::*;

    /// A bridge paired with a game in `dir`, as after two heartbeats at `now`.
    fn paired(dir: &Path, now: Instant) -> (Bridge, tokio::sync::mpsc::UnboundedReceiver<ToNet>) {
        let (to_net, mut net) = tokio::sync::mpsc::unbounded_channel();
        let mut bridge = Bridge::new(
            vec![dir.to_path_buf()],
            to_net,
            std::sync::mpsc::channel().1,
            Arc::new(AtomicBool::new(false)),
            SharedPublished::default(),
            true,
        );
        for hb in 1..=2 {
            heartbeat(dir, hb);
            bridge.scan_at(now);
        }
        assert!(matches!(net.try_recv(), Ok(ToNet::Game(Some(_)))));
        (bridge, net)
    }

    fn heartbeat(dir: &Path, hb: u32) {
        let body = format!(r#"{{"sid":"s1","hb":{hb},"ready":true}}"#);
        fs::write(dir.join("game.json"), body).unwrap();
    }

    /// A stalled disk or a dragged window title freezes a game for many
    /// seconds; dropping it would end the session for every guest.
    #[test]
    fn a_frozen_game_is_not_given_up_at_once() {
        let dir = tempfile::tempdir().unwrap();
        let start = Instant::now();
        let (mut bridge, mut net) = paired(dir.path(), start);
        bridge.scan_at(start + Duration::from_secs(14));
        assert!(net.try_recv().is_err(), "a 29 s freeze keeps the session");
        bridge.scan_at(start + Duration::from_secs(16));
        assert!(matches!(net.try_recv(), Ok(ToNet::Game(None))));
    }

    /// Send one message and write it out; the number of the next batch.
    fn deliver(bridge: &mut Bridge) -> u64 {
        bridge.pending.push((1, false, "{}".into()));
        bridge.flush_inbound();
        bridge.paired.as_ref().unwrap().in_seq
    }

    fn batch(bridge: &Bridge, seq: u64) -> PathBuf {
        let p = bridge.paired.as_ref().unwrap();
        p.info.dir.join(format!("l_{}_s1_{seq}.json", bridge.epoch))
    }

    /// The game reads in order but may fail to delete a batch (antivirus on
    /// Windows). That file must not count as unread for ever.
    #[test]
    fn a_batch_the_game_could_not_delete_does_not_stop_delivery() {
        let dir = tempfile::tempdir().unwrap();
        let (mut bridge, _net) = paired(dir.path(), Instant::now());
        for n in 0..3 * MAX_BACKLOG {
            assert_eq!(deliver(&mut bridge), n + 1, "batch {n} was held back");
            // Consumed, except the first one.
            if n > 0 {
                fs::remove_file(batch(&bridge, n)).unwrap();
            }
        }
        assert!(!batch(&bridge, 0).exists(), "the leftover is cleared away");
    }

    /// With every file still there nothing was read: keep holding back.
    #[test]
    fn a_slow_game_is_held_back_and_loses_nothing() {
        let dir = tempfile::tempdir().unwrap();
        let (mut bridge, _net) = paired(dir.path(), Instant::now());
        for _ in 0..2 * MAX_BACKLOG {
            deliver(&mut bridge);
        }
        assert_eq!(bridge.paired.as_ref().unwrap().in_seq, MAX_BACKLOG);
        assert_eq!(bridge.pending.len() as u64, MAX_BACKLOG);
        assert!((0..MAX_BACKLOG).all(|n| batch(&bridge, n).exists()));
    }

    /// A companion killed while writing a received file leaves a `.tmp` of up
    /// to 64 MB behind; the next start removes it.
    #[test]
    fn leftovers_of_an_earlier_run_are_removed() {
        let dir = tempfile::tempdir().unwrap();
        let left = [
            "blob_in_2_1.dat",
            "blob_1.tmp",
            "link.tmp",
            "link.json.tmp",
            "report.json.tmp",
            "l_x_0.json",
            "l_x_1.json.tmp",
        ];
        let kept = ["game.json", "game.tmp", "control.json", "dev_cmd_1.json"];
        for name in left.iter().chain(&kept) {
            fs::write(dir.path().join(name), "x").unwrap();
        }
        Bridge::clean_dir(dir.path());
        for name in left {
            assert!(!dir.path().join(name).exists(), "{name} left behind");
        }
        for name in kept {
            assert!(dir.path().join(name).exists(), "{name} removed");
        }
    }

    /// The bug report is written from its own thread while the bridge writes
    /// batches into the same folder: neither may end up with the other's text.
    #[test]
    fn concurrent_writes_do_not_mix() {
        let dir = tempfile::tempdir().unwrap();
        let other = dir.path().to_path_buf();
        let done = Arc::new(AtomicBool::new(false));
        let finished = done.clone();
        let report = std::thread::spawn(move || {
            let mut wrong = 0;
            while !finished.load(Ordering::Relaxed) {
                let ok = write_atomic(&other, "report.json", b"report").is_ok();
                if !ok || fs::read(other.join("report.json")).ok().as_deref() != Some(b"report") {
                    wrong += 1;
                }
            }
            wrong
        });
        let mut wrong = 0;
        for n in 0..3000 {
            let name = format!("l_x_{n}.json");
            let ok = write_atomic(dir.path(), &name, name.as_bytes()).is_ok();
            if !ok || fs::read(dir.path().join(&name)).ok() != Some(name.into_bytes()) {
                wrong += 1;
            }
        }
        done.store(true, Ordering::Relaxed);
        assert_eq!(
            (wrong, report.join().unwrap()),
            (0, 0),
            "(batches, reports)"
        );
    }

    /// The messages of a batch that cannot be read are gone. Running on would
    /// leave a gap, so the pairing and with it the session start over.
    #[test]
    fn an_unreadable_batch_from_the_game_restarts_the_session() {
        let dir = tempfile::tempdir().unwrap();
        let (to_net, mut net) = tokio::sync::mpsc::unbounded_channel();
        let (_game_tx, from_net) = std::sync::mpsc::channel();
        let mut bridge = Bridge::new(
            vec![dir.path().to_path_buf()],
            to_net,
            from_net,
            Arc::new(AtomicBool::new(false)),
            SharedPublished::default(),
            true,
        );
        let game = |hb: u32| {
            let body = format!(r#"{{"sid":"s1","hb":{hb},"ready":true}}"#);
            fs::write(dir.path().join("game.json"), body).unwrap();
        };
        game(1);
        bridge.scan();
        game(2);
        bridge.scan();
        assert!(matches!(net.try_recv(), Ok(ToNet::Game(Some(_)))));
        let epoch = bridge.epoch.clone();

        let batch = dir.path().join(format!("g_s1_{epoch}_0.json"));
        fs::write(batch, "{\"m\":[{\"to\":-1,\"d\":").unwrap();
        bridge.read_outbound();
        assert!(
            matches!(net.try_recv(), Ok(ToNet::Game(None))),
            "the session ends"
        );

        // The same game is paired again, under a new epoch.
        game(3);
        bridge.scan();
        assert!(matches!(net.try_recv(), Ok(ToNet::Game(Some(_)))));
        assert_ne!(bridge.epoch, epoch);
    }

    /// A folder that appears later and belongs to another companion is not
    /// read, written or cleaned up.
    #[test]
    fn a_folder_another_companion_holds_is_left_alone() {
        let root = tempfile::tempdir().unwrap();
        let dir = root.path().join("ipc");
        let (to_net, mut net) = tokio::sync::mpsc::unbounded_channel();
        let mut bridge = Bridge::new(
            vec![dir.clone()],
            to_net,
            std::sync::mpsc::channel().1,
            Arc::new(AtomicBool::new(false)),
            SharedPublished::default(),
            true,
        );
        fs::create_dir_all(&dir).unwrap();
        let _other = crate::lock_dir(&dir).unwrap().unwrap();
        fs::write(dir.join("link.json"), "theirs").unwrap();
        fs::write(dir.join("control.json"), r#"{"seq":1,"mode":"off"}"#).unwrap();
        for hb in 1..=2 {
            heartbeat(&dir, hb);
            bridge.scan();
        }
        bridge.read_control(false);
        assert!(net.try_recv().is_err(), "their game and menu are not ours");
        bridge.write_link();
        bridge.remove_link();
        assert_eq!(fs::read_to_string(dir.join("link.json")).unwrap(), "theirs");
    }
}
