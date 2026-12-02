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
