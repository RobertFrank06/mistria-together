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
