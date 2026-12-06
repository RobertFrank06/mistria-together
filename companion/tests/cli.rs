//! The command line: the removed terminal session commands point at the game.

use std::process::Command;

#[test]
fn host_and_join_point_at_the_game_menu() {
    for args in [
        &["host"][..],
        &["join", "127.0.0.1"],
        &["host", "--relay", "x:1"],
    ] {
        let out = Command::new(env!("CARGO_BIN_EXE_mistria-together"))
            .args(args)
            .output()
            .unwrap();
        assert_eq!(out.status.code(), Some(2), "{args:?}");
        let err = String::from_utf8_lossy(&out.stderr);
        assert!(
            err.contains("removed in 1.4") && err.contains("F9"),
            "{args:?}: {err}"
        );
    }
}

/// A spawned companion that is killed when the test ends, also when it ends in
/// a panic: a leaked one runs on for ever.
#[cfg(unix)]
struct Daemon(std::process::Child);

#[cfg(unix)]
impl std::ops::Deref for Daemon {
    type Target = std::process::Child;
    fn deref(&self) -> &Self::Target {
        &self.0
    }
}

#[cfg(unix)]
impl std::ops::DerefMut for Daemon {
    fn deref_mut(&mut self) -> &mut Self::Target {
        &mut self.0
    }
}

#[cfg(unix)]
impl Drop for Daemon {
    fn drop(&mut self) {
        let _ = self.0.kill();
        let _ = self.0.wait();
    }
}

/// The background companion with its own home, so it never touches the real
/// log or game folder.
#[cfg(unix)]
fn daemon(home: &std::path::Path) -> Daemon {
    daemon_with(home, &[])
}

#[cfg(unix)]
fn daemon_with(home: &std::path::Path, args: &[&str]) -> Daemon {
    let child = Command::new(env!("CARGO_BIN_EXE_mistria-together"))
        .arg("daemon")
        .arg("--data-dir")
        .arg(home.join("data"))
        .args(args)
        .env("HOME", home)
        .env("XDG_DATA_HOME", home.join("share"))
        .stdout(std::process::Stdio::null())
        .stderr(std::process::Stdio::null())
        .spawn()
        .unwrap();
    Daemon(child)
}

#[cfg(unix)]
fn wait_for(what: &str, mut ready: impl FnMut() -> bool) {
    let start = std::time::Instant::now();
    while !ready() {
        assert!(
            start.elapsed().as_secs() < 10,
            "timed out waiting for {what}"
        );
        std::thread::sleep(std::time::Duration::from_millis(50));
    }
}

/// Two games on one computer run one companion each (`--instance`).
#[cfg(unix)]
#[test]
fn each_instance_has_its_own_log() {
    let home = tempfile::tempdir().unwrap();
    let logs = home.path().join(if cfg!(target_os = "macos") {
        "Library/Application Support/MistriaTogether"
    } else {
        "share/mistria-together"
    });
    let started = |name: &str| {
        std::fs::read_to_string(logs.join(name))
            .unwrap_or_default()
            .contains("waiting for the game")
    };
    let mut running = Vec::new();
    for instance in ["a", "b"] {
        let ipc = mistria_together::paths::ipc_dir(&home.path().join("data"), Some(instance));
        std::fs::create_dir_all(&ipc).unwrap();
        running.push(daemon_with(home.path(), &["--instance", instance]));
        wait_for(instance, || started(&format!("companion_{instance}.log")));
    }
}

/// `systemctl stop`, logging out and `pkill` send SIGTERM, not Ctrl+C.
#[cfg(unix)]
#[test]
fn a_stopped_daemon_removes_its_status_file() {
    let home = tempfile::tempdir().unwrap();
    let ipc = mistria_together::paths::ipc_dir(&home.path().join("data"), None);
    std::fs::create_dir_all(&ipc).unwrap();
    // The in-game menu wrote this: the companion starts publishing its status.
    std::fs::write(ipc.join("control.json"), "{}").unwrap();
    let mut child = daemon(home.path());
    wait_for("link.json", || ipc.join("link.json").exists());
    assert!(Command::new("kill")
        .args(["-TERM", &child.id().to_string()])
        .status()
        .unwrap()
        .success());
    let status = child.wait().unwrap();
    assert!(!ipc.join("link.json").exists(), "link.json left behind");
    assert!(status.success(), "{status:?}");
}

/// A second start is refused and must leave the running one's log alone.
#[cfg(unix)]
#[test]
fn a_second_daemon_keeps_the_running_ones_log() {
    let home = tempfile::tempdir().unwrap();
    let ipc = mistria_together::paths::ipc_dir(&home.path().join("data"), None);
    std::fs::create_dir_all(&ipc).unwrap();
    // Where `install::log_file` puts it with this home.
    let log = home.path().join(if cfg!(target_os = "macos") {
        "Library/Application Support/MistriaTogether/companion.log"
    } else {
        "share/mistria-together/companion.log"
    });
    let read = || std::fs::read_to_string(&log).unwrap_or_default();
    let first = daemon(home.path());
    wait_for("the first log", || read().contains("waiting for the game"));
    let before = read();
    let second = daemon(home.path()).wait().unwrap();
    let after = read();
    drop(first);
    assert!(!second.success());
    assert!(after.starts_with(&before), "log replaced: {after:?}");
}

/// Reinstalling without systemd stops the old companion and starts the new one
/// at once, while the old one is still shutting down.
#[cfg(unix)]
#[test]
fn a_new_daemon_takes_over_from_one_that_is_stopping() {
    let home = tempfile::tempdir().unwrap();
    let ipc = mistria_together::paths::ipc_dir(&home.path().join("data"), None);
    std::fs::create_dir_all(&ipc).unwrap();
    std::fs::write(ipc.join("control.json"), "{}").unwrap();
    let mut old = daemon(home.path());
    wait_for("the old daemon", || ipc.join("link.json").exists());
    let mut new = daemon(home.path());
    std::thread::sleep(std::time::Duration::from_millis(300));
    let _ = Command::new("kill")
        .args(["-TERM", &old.id().to_string()])
        .status();
    let _ = old.wait();
    std::thread::sleep(std::time::Duration::from_secs(1));
    let running = new.try_wait().unwrap().is_none();
    assert!(running, "the new daemon gave up");
}

/// Logging to a console that is gone (a closed terminal, a broken pipe) must
/// not end the program: `println!` panics there, and a panic aborts it.
#[cfg(unix)]
#[test]
fn a_closed_console_does_not_stop_the_companion() {
    use std::io::Write;
    use std::net::TcpStream;

    let port = std::net::TcpListener::bind("127.0.0.1:0")
        .unwrap()
        .local_addr()
        .unwrap()
        .port();
    let mut child = Command::new(env!("CARGO_BIN_EXE_mistria-together"))
        .args(["relay", "--port", &port.to_string()])
        .stdout(std::process::Stdio::piped())
        .stderr(std::process::Stdio::null())
        .spawn()
        .unwrap();
    // Nobody reads the other end any more.
    drop(child.stdout.take());
    let child = std::sync::Mutex::new(Daemon(child));
    wait_for("the relay to listen", || {
        TcpStream::connect(("127.0.0.1", port)).is_ok()
    });
    // Connections make it log; each line goes to the dead console.
    for _ in 0..5 {
        if let Ok(mut s) = TcpStream::connect(("127.0.0.1", port)) {
            let _ = s.write_all(b"not a frame\n");
        }
        std::thread::sleep(std::time::Duration::from_millis(100));
    }
    std::thread::sleep(std::time::Duration::from_millis(500));
    let alive = child.lock().unwrap().0.try_wait().unwrap().is_none();
    assert!(alive, "the companion ended when its console was gone");
}
