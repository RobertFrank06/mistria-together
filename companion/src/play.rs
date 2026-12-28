//! `play`, for Steam's launch options: bring the mod up to date, then start the game.
//! Whatever goes wrong before that, the game is started.

use anyhow::{Context, Result};
use std::ffi::OsString;
use std::process::Command;

/// What the player pastes into the game's launch options in Steam.
pub fn launch_options() -> Option<String> {
    let exe = crate::install::installed_exe()?;
    Some(format!("\"{}\" play %command%", exe.display()))
}

pub fn play(command: &[OsString]) -> Result<()> {
    crate::log_to_file(crate::install::log_file(Some("play")), false);
    if crate::update::wanted() && crate::process::game_runs() != Some(true) {
        crate::update::before_game();
    }
    helper();
    start(command)
}

/// systemd starts the helper with the game. Elsewhere it waits since the login; one
/// that has died since is replaced (two at once: the second ends by itself).
fn helper() {
    if cfg!(target_os = "linux") {
        return;
    }
    let Ok(exe) = std::env::current_exe() else {
        return;
    };
    let mut daemon = Command::new(exe);
    daemon
        .arg("daemon")
        .env(crate::ONE_GAME, "1")
        .stdin(std::process::Stdio::null())
        .stdout(std::process::Stdio::null())
        .stderr(std::process::Stdio::null());
    #[cfg(windows)]
    {
        use std::os::windows::process::CommandExt;
        const NO_WINDOW: u32 = 0x0800_0000;
        daemon.creation_flags(NO_WINDOW);
    }
    if let Err(e) = daemon.spawn() {
        crate::log!("play: the helper did not start: {e}");
    }
}

/// On Unix the game takes this program's place, so Steam sees only the game.
fn start(command: &[OsString]) -> Result<()> {
    let (program, args) = command.split_first().context("no game to start")?;
    let mut game = Command::new(program);
    game.args(args);
    #[cfg(unix)]
    {
        use std::os::unix::process::CommandExt;
        Err(game.exec()).context("the game did not start")
    }
    #[cfg(not(unix))]
    {
        let mut child = game.spawn().context("the game did not start")?;
        close_console();
        std::process::exit(child.wait()?.code().unwrap_or(0));
    }
}

/// The window with the update's progress goes away when the game comes.
#[cfg(windows)]
fn close_console() {
    #[link(name = "kernel32")]
    extern "system" {
        fn FreeConsole() -> i32;
    }
    // SAFETY: takes nothing; fails harmlessly without a console.
    unsafe {
        FreeConsole();
    }
}

#[cfg(not(any(unix, windows)))]
fn close_console() {}
