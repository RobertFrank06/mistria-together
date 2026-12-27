// SPDX-License-Identifier: GPL-3.0-or-later
use mistria_together::{Companion, Mode, Options};

#[tokio::test]
async fn second_companion_on_same_folder_is_refused() {
    let dir = tempfile::tempdir().unwrap();
    let opts = Options {
        mode: Mode::Menu,
        password: None,
        ipc_dirs: vec![dir.path().to_path_buf()],
        rescan: None,
    };
    let first = Companion::start(opts.clone()).await.unwrap();
    let second = Companion::start(opts.clone()).await;
    assert!(second.is_err(), "second companion must be refused");
    drop(first);
    // The lock is released with the first companion.
    Companion::start(opts).await.unwrap();
}

#[tokio::test]
async fn a_folder_that_appears_later_is_locked_too() {
    let root = tempfile::tempdir().unwrap();
    let dir = root.path().join("data/mod_data/mistria_together/ipc");
    let opts = Options {
        mode: Mode::Menu,
        password: None,
        ipc_dirs: vec![dir.clone()],
        rescan: None,
    };
    let _first = Companion::start(opts.clone()).await.unwrap();
    // The game's first run makes the folder.
    std::fs::create_dir_all(&dir).unwrap();
    std::thread::sleep(std::time::Duration::from_secs(1));
    let second = Companion::start(opts).await;
    assert!(second.is_err(), "second companion must be refused");
}
