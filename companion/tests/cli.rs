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

/// The background companion with its own home, so it never touches the real
/// log or game folder.
#[cfg(unix)]
fn daemon(home: &std::path::Path) -> std::process::Child {
    Command::new(env!("CARGO_BIN_EXE_mistria-together"))
        .arg("daemon")
        .arg("--data-dir")
        .arg(home.join("data"))
        .env("HOME", home)
        .env("XDG_DATA_HOME", home.join("share"))
        .stdout(std::process::Stdio::null())
        .stderr(std::process::Stdio::null())
        .spawn()
        .unwrap()
}

#[cfg(unix)]
fn wait_for(what: &str, mut ready: impl FnMut() -> bool) {
    let start = std::time::Instant::now();
    while !ready() {
        assert!(start.elapsed().as_secs() < 10, "timed out waiting for {what}");
        std::thread::sleep(std::time::Duration::from_millis(50));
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
