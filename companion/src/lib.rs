//! Mistria Together companion: the networking half of the co-op mod.
//!
//! The mod inside the game cannot open sockets, so this program does it on
//! its behalf: it talks to the game through files ([`bridge`]) and to other
//! players through a session hub ([`hub`], [`client`]).

pub mod blob;
pub mod bridge;
pub mod client;
pub mod hub;
pub mod install;
pub mod lan;
pub mod paths;
pub mod play;
pub mod process;
pub mod proto;
pub mod report;
pub mod steam;
pub mod tunnel;
pub mod update;

use anyhow::Result;
use std::net::SocketAddr;
use std::path::PathBuf;
use std::sync::atomic::{AtomicBool, Ordering};
use std::sync::Arc;

static LOG_FILE: std::sync::Mutex<Option<LogFile>> = std::sync::Mutex::new(None);
/// Held as long as this process owns the log file.
static LOG_LOCK: std::sync::OnceLock<std::fs::File> = std::sync::OnceLock::new();

/// A log that reaches this size is moved to `.log.old` and started again: the
/// background companion runs for weeks, and writes every few seconds while it
/// cannot reach a host.
const LOG_LIMIT: u64 = 5 * 1024 * 1024;

struct LogFile {
    /// None when the file could not be created.
    file: Option<std::fs::File>,
    path: PathBuf,
    written: u64,
    limit: u64,
}

impl LogFile {
    /// Start a new file, keeping the one before it as `.log.old`.
    fn start(path: PathBuf, limit: u64) -> LogFile {
        let _ = std::fs::rename(&path, path.with_extension("log.old"));
        let file = std::fs::File::create(&path).ok();
        LogFile {
            file,
            path,
            written: 0,
            limit,
        }
    }

    /// Write on in the file that is there.
    fn resume(path: PathBuf, limit: u64) -> LogFile {
        let file = std::fs::OpenOptions::new()
            .create(true)
            .append(true)
            .open(&path)
            .ok();
        let written = file
            .as_ref()
            .and_then(|f| f.metadata().ok())
            .map_or(0, |m| m.len());
        LogFile {
            file,
            path,
            written,
            limit,
        }
    }

    fn write(&mut self, line: &str) {
        use std::io::Write;
        if self.written >= self.limit {
            self.file = None; // closed before it is renamed
            *self = LogFile::start(std::mem::take(&mut self.path), self.limit);
        }
        if let Some(file) = self.file.as_mut() {
            let _ = writeln!(file, "{line}");
            self.written += line.len() as u64 + 1;
        }
    }
}

/// Also write log lines to a file (the background companion has no window).
/// `resume`: this program follows one of the same run and goes on in its file.
pub fn log_to_file(path: Option<PathBuf>, resume: bool) {
    let Some(path) = path else { return };
    if let Some(parent) = path.parent() {
        let _ = std::fs::create_dir_all(parent);
    }
    // A companion that is already running keeps its log: a second start (which
    // is about to be refused) must not move it away.
    let Ok(lock) = std::fs::OpenOptions::new()
        .create(true)
        .truncate(false)
        .write(true)
        .open(path.with_extension("log.lock"))
    else {
        return;
    };
    // One that is shutting down (a reinstall stops it and starts us at once)
    // is waited for: it releases this lock last, after the folder locks.
    let asked = std::time::Instant::now();
    while lock.try_lock().is_err() {
        if asked.elapsed() > std::time::Duration::from_secs(3) {
            return;
        }
        std::thread::sleep(std::time::Duration::from_millis(50));
    }
    let _ = LOG_LOCK.set(lock);
    // Keep the previous run's log next to the new one.
    *LOG_FILE.lock().unwrap() = Some(if resume {
        LogFile::resume(path, LOG_LIMIT)
    } else {
        LogFile::start(path, LOG_LIMIT)
    });
}

/// "2026-11-27 12:34:56" (UTC) from seconds since 1970, without a date library.
fn utc_stamp(secs: u64) -> String {
    let days = (secs / 86_400) as i64;
    // Days since 1970-01-01 to a civil date (H. Hinnant's algorithm).
    let z = days + 719_468;
    let era = z.div_euclid(146_097);
    let doe = z.rem_euclid(146_097);
    let yoe = (doe - doe / 1_460 + doe / 36_524 - doe / 146_096) / 365;
    let doy = doe - (365 * yoe + yoe / 4 - yoe / 100);
    let mp = (5 * doy + 2) / 153;
    let day = doy - (153 * mp + 2) / 5 + 1;
    let month = if mp < 10 { mp + 3 } else { mp - 9 };
    let year = yoe + era * 400 + i64::from(month <= 2);
    format!(
        "{year:04}-{month:02}-{day:02} {:02}:{:02}:{:02}",
        (secs / 3600) % 24,
        (secs / 60) % 60,
        secs % 60
    )
}

#[cfg(test)]
mod log_tests {
    use super::LogFile;

    #[test]
    fn a_full_log_starts_again_and_keeps_one_before() {
        let dir = tempfile::tempdir().unwrap();
        let path = dir.path().join("companion.log");
        std::fs::write(&path, "last run\n").unwrap();
        let mut log = LogFile::start(path.clone(), 20);
        let read = |p: &std::path::Path| std::fs::read_to_string(p).unwrap();
        let old = path.with_extension("log.old");
        assert_eq!(read(&old), "last run\n");
        for n in 0..5 {
            log.write(&format!("line number {n}"));
        }
        // Two lines pass the limit of 20 bytes, so the third starts a new file.
        assert_eq!(read(&path), "line number 4\n");
        assert_eq!(read(&old), "line number 2\nline number 3\n");
    }
}

#[cfg(test)]
mod stamp_tests {
    use super::utc_stamp;

    #[test]
    fn stamps_are_dated() {
        assert_eq!(utc_stamp(0), "1970-01-01 00:00:00");
        assert_eq!(utc_stamp(1_800_000_000), "2027-01-15 08:00:00");
        assert_eq!(utc_stamp(951_782_400), "2000-02-29 00:00:00");
    }
}

#[doc(hidden)]
pub fn log_line(args: std::fmt::Arguments<'_>) {
    let secs = std::time::SystemTime::now()
        .duration_since(std::time::UNIX_EPOCH)
        .map(|d| d.as_secs())
        .unwrap_or(0);
    let line = format!("[{}] {}", utc_stamp(secs), args);
    // Not `println!`: it panics when the console is gone (a closed terminal, a
    // broken pipe), and a panic aborts the whole program. The log file is the
    // record that matters.
    {
        use std::io::Write;
        let _ = writeln!(std::io::stdout(), "{line}");
    }
    if let Some(log) = LOG_FILE.lock().unwrap().as_mut() {
        log.write(&line);
    }
}

#[macro_export]
macro_rules! log {
    ($($arg:tt)*) => { $crate::log_line(format_args!($($arg)*)) };
}

/// Set for a supervising companion that ends with the game instead of waiting on.
pub const ONE_GAME: &str = "MISTRIA_TOGETHER_ONE_GAME";

#[derive(Debug, Clone)]
pub enum Mode {
    /// Do nothing until the player picks Host or Join in the game's menu.
    /// This is how the companion runs in the background.
    Menu,
    /// Host a session. With `relay` set the session lives on that remote hub
    /// instead of one started here.
    Host { port: u16, relay: Option<String> },
    /// Join the session at `addr`.
    Join { addr: String },
}

#[derive(Debug, Clone)]
pub struct Options {
    pub mode: Mode,
    pub password: Option<String>,
    /// Directories a game may exchange files in.
    pub ipc_dirs: Vec<PathBuf>,
    /// With auto-detection (no `--data-dir`): keep looking for new game folders
    /// while idle. The value is the `--instance` name, if any.
    pub rescan: Option<Option<String>>,
}

/// A running companion. Dropping it shuts everything down.
pub struct Companion {
    /// Address of the embedded hub when started in host mode.
    pub hub_addr: Option<SocketAddr>,
    stop: Arc<AtomicBool>,
    net: tokio::task::JoinHandle<()>,
    lan: tokio::task::JoinHandle<()>,
    steam: tokio::task::JoinHandle<()>,
    bridge: Option<std::thread::JoinHandle<()>>,
}

/// Take an exclusive lock on one exchange folder, so two companions never write
/// the same `link.json`. `Ok(None)` when the folder does not exist (yet).
pub(crate) fn lock_dir(dir: &std::path::Path) -> Result<Option<std::fs::File>> {
    if !dir.is_dir() {
        return Ok(None);
    }
    let file = std::fs::OpenOptions::new()
        .create(true)
        .truncate(false)
        .write(true)
        .open(dir.join("companion.lock"))?;
    match file.try_lock() {
        Ok(()) => Ok(Some(file)),
        Err(std::fs::TryLockError::WouldBlock) => anyhow::bail!(
            "another companion is already running for {} (the background companion?). \
             Use the game's menu, or stop it first",
            dir.display()
        ),
        Err(std::fs::TryLockError::Error(e)) => Err(e.into()),
    }
}

/// A lock per existing exchange folder (`None`: the bridge locks it when it
/// appears).
fn lock_dirs(dirs: &[PathBuf]) -> Result<Vec<Option<std::fs::File>>> {
    dirs.iter().map(|dir| lock_dir(dir)).collect()
}

impl Companion {
    pub async fn start(opts: Options) -> Result<Companion> {
        let locks = lock_dirs(&opts.ipc_dirs)?;
        let mut hub = None;
        let mut hub_addr = None;
        let initial = match &opts.mode {
            Mode::Menu => client::Desired::Off,
            Mode::Host { port, relay: None } => {
                // Started here rather than lazily so a busy port is reported at once.
                let key = format!("{}{}", bridge::new_epoch(), bridge::new_epoch());
                let started = hub::Hub::start(
                    SocketAddr::from(([0, 0, 0, 0], *port)),
                    hub::HubConfig {
                        password: opts.password.clone(),
                        host_key: Some(key.clone()),
                    },
                )
                .await?;
                hub_addr = Some(started.tcp_addr);
                let actual = started.tcp_addr.port();
                hub = Some(client::LocalHub { hub: started, key });
                client::Desired::Host {
                    port: actual,
                    relay: None,
                }
            }
            Mode::Host {
                port,
                relay: Some(addr),
            } => client::Desired::Host {
                port: *port,
                relay: Some(addr.clone()),
            },
            Mode::Join { addr } => client::Desired::Join { addr: addr.clone() },
        };

        let published: bridge::SharedPublished = Default::default();
        let (to_net, from_bridge) = tokio::sync::mpsc::unbounded_channel();
        let (to_game, from_net) = std::sync::mpsc::channel();
        let stop = Arc::new(AtomicBool::new(false));
        let adopt = matches!(opts.mode, Mode::Menu);
        let bridge = bridge::Bridge::new(
            opts.ipc_dirs.clone(),
            to_net,
            from_net,
            stop.clone(),
            published.clone(),
            adopt,
        )
        .with_rescan(opts.rescan.clone())
        .with_locks(locks);
        let bridge = std::thread::Builder::new()
            .name("bridge".into())
            .spawn(move || bridge.run())?;
        let beacon_id = bridge::new_epoch();
        let lan = tokio::spawn(lan::listen(published.clone(), beacon_id.clone()));
        let steam = tokio::spawn(steam::run(published.clone()));
        let net = tokio::spawn(client::run(
            client::NetOptions {
                initial,
                password: opts.password.clone(),
                hub,
                published,
                beacon_id,
            },
            from_bridge,
            to_game,
        ));
        Ok(Companion {
            hub_addr,
            stop,
            net,
            lan,
            steam,
            bridge: Some(bridge),
        })
    }

    pub fn stop(mut self) {
        self.shutdown();
    }

    fn shutdown(&mut self) {
        self.stop.store(true, Ordering::Relaxed);
        self.net.abort();
        self.lan.abort();
        self.steam.abort();
        if let Some(handle) = self.bridge.take() {
            let _ = handle.join();
        }
    }
}

impl Drop for Companion {
    fn drop(&mut self) {
        self.shutdown();
    }
}

#[cfg(test)]
mod lock_tests {
    use super::*;

    #[test]
    fn a_folder_has_one_companion_and_a_missing_one_is_skipped() {
        let dir = std::env::temp_dir().join(format!("mt-lock-{}", std::process::id()));
        std::fs::create_dir_all(&dir).unwrap();
        let first = lock_dir(&dir).unwrap();
        assert!(first.is_some(), "the first companion gets the folder");
        assert!(lock_dir(&dir).is_err(), "a second one is refused");
        assert!(lock_dir(&dir.join("missing")).unwrap().is_none());
        drop(first);
        assert!(
            lock_dir(&dir).unwrap().is_some(),
            "free again once released"
        );
        let _ = std::fs::remove_dir_all(&dir);
    }
}
