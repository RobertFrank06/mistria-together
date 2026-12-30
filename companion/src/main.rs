use anyhow::{bail, Result};
use clap::{Parser, Subcommand};
use mistria_together::proto::DEFAULT_PORT;
use mistria_together::{hub, log, paths, Companion, Mode, Options};
use std::io::Write;
use std::net::SocketAddr;
use std::path::PathBuf;

#[derive(Parser)]
#[command(
    name = "mistria-together",
    version,
    about = "Companion for the Mistria Together co-op mod.\n\nRun it without arguments once to set it up; after that, host and join from the game's Multiplayer menu."
)]
struct Cli {
    #[command(subcommand)]
    command: Option<Command>,

    /// The game's save-data folder, if it is not found automatically.
    #[arg(long, global = true, value_name = "DIR")]
    data_dir: Option<PathBuf>,

    /// Instance name, for running two games on one machine
    /// (the game reads it from MISTRIA_TOGETHER_INSTANCE).
    #[arg(long, global = true, value_name = "NAME")]
    instance: Option<String>,

    /// Relay password (for `relay`). A farm's password is set in the game,
    /// under Host settings.
    #[arg(
        long,
        global = true,
        env = "MISTRIA_TOGETHER_PASSWORD",
        hide_env_values = true
    )]
    password: Option<String>,
}

#[derive(Subcommand)]
enum Command {
    /// Removed in 1.4: host from the game's Multiplayer menu.
    #[command(hide = true)]
    Host {
        #[arg(trailing_var_arg = true, allow_hyphen_values = true)]
        rest: Vec<String>,
    },
    /// Removed in 1.4: join from the game's Multiplayer menu.
    #[command(hide = true)]
    Join {
        #[arg(trailing_var_arg = true, allow_hyphen_values = true)]
        rest: Vec<String>,
    },
    /// Set everything up: start with the game from now on (no window) and
    /// hand the mod to MOMI. This is also what
    /// happens when the program is started without arguments.
    Install,
    /// Undo `install`.
    Uninstall,
    /// For Steam's launch options: bring the mod up to date, then start the game
    /// (`mistria-together play %command%`).
    Play {
        #[arg(trailing_var_arg = true, allow_hyphen_values = true, required = true)]
        command: Vec<std::ffi::OsString>,
    },
    /// An update gets itself ready (`update.rs`).
    #[command(hide = true)]
    UpdatePrepare,
    /// An update puts itself in place (`update.rs`).
    #[command(hide = true)]
    UpdateApply,
    /// Run in the background mode `install` sets up: wait for the game and
    /// do what the player picks in its Multiplayer menu.
    Daemon,
    /// Write a ZIP with the logs for a bug report to your desktop (or
    /// downloads) folder. It holds no saves and no password; the logs name the
    /// addresses you hosted or joined.
    Logs,
    /// Try the Steam connection by itself, with Steam running. Shows your
    /// address and which friends are in the game; with `--to`, measures the
    /// connection to a friend who runs this command too.
    #[command(hide = true)]
    SteamTest {
        /// The friend's address (`steam:...`), as their window shows it.
        #[arg(long, value_name = "ADDRESS")]
        to: Option<String>,
        /// Send this friend an invitation.
        #[arg(long, value_name = "ADDRESS")]
        invite: Option<String>,
        /// How long to stay open.
        #[arg(long, default_value_t = 300)]
        seconds: u64,
    },
    /// Run a standalone relay server. It needs no game: host and guests all
    /// connect to it, so nobody at home has to forward a port.
    Relay {
        #[arg(long, default_value_t = DEFAULT_PORT)]
        port: u16,
    },
}

fn pause_if_double_clicked() {
    // Started without a terminal of its own (double-click on Windows): keep
    // the window open long enough to read.
    if cfg!(windows) && std::env::var_os("PROMPT").is_none() {
        print!("\nPress Enter to close.");
        let _ = std::io::stdout().flush();
        let _ = std::io::stdin().read_line(&mut String::new());
    }
}

fn run_setup(install: bool) -> ! {
    let result = if install {
        mistria_together::install::install()
    } else {
        mistria_together::install::uninstall()
    };
    let code = match result {
        Ok(lines) => {
            println!("Mistria Together {}\n", env!("CARGO_PKG_VERSION"));
            for line in lines {
                println!("  * {line}");
            }
            0
        }
        Err(e) => {
            eprintln!("Setup failed: {e:#}");
            1
        }
    };
    pause_if_double_clicked();
    std::process::exit(code)
}

/// Does Steam let this program talk to a friend's, next to the running game?
async fn steam_test(to: Option<&str>, invite: Option<&str>, seconds: u64) -> Result<()> {
    use mistria_together::{steam, tunnel::Event};
    use std::time::{Duration, Instant};
    let player = |addr: Option<&str>| match addr {
        None => Ok(None),
        Some(a) => match steam::parse_address(a) {
            Some(id) => Ok(Some(id)),
            None => bail!("{a} is not an address like steam:7656119..."),
        },
    };
    let (to, invite) = (player(to)?, player(invite)?);
    let Some(library) = steam::library() else {
        bail!("the game's Steam library was not found (is the game installed through Steam?)");
    };
    let (steam, mut events) = steam::Steam::open(&library, paths::STEAM_APP_ID)?;
    println!("Steam is open. Your address: {}", steam::address(steam.me));
    steam.set_farm(Some("Connection test"), false, false);
    for f in steam.friends().iter().filter(|f| f.playing) {
        println!(
            "In the game: {} ({}) {:?}",
            f.name,
            steam::address(f.id),
            f.farm
        );
    }
    if let Some(friend) = invite {
        println!("Invitation sent: {}", steam.invite(friend));
    }
    let wire = steam.wire();
    let start = Instant::now();
    let mut next = Instant::now();
    let (mut sent, mut answers) = (0u32, [Vec::new(), Vec::new()]);
    while start.elapsed() < Duration::from_secs(seconds) {
        if let Some(friend) = to {
            if Instant::now() >= next && sent < 100 {
                next = Instant::now() + Duration::from_millis(100);
                let mut ping = b"ping".to_vec();
                ping.extend(start.elapsed().as_micros().to_le_bytes());
                for reliable in [true, false] {
                    let result = wire.send(friend, reliable, &ping);
                    if sent == 0 {
                        println!("first message (reliable: {reliable}): {result:?}");
                    }
                }
                sent += 1;
            } else if sent == 100 && next.elapsed() > Duration::from_secs(3) {
                break;
            }
        }
        for join in steam.take_joins() {
            println!("Asked to join {join} (Join Game or an invitation)");
        }
        let Ok(Some(event)) = tokio::time::timeout(Duration::from_millis(20), events.recv()).await
        else {
            continue;
        };
        match event {
            Event::Lost(id) => println!("lost {}", steam::address(id)),
            Event::Message {
                from,
                reliable,
                mut data,
            } => {
                if data.starts_with(b"ping") {
                    data[..4].copy_from_slice(b"pong");
                    wire.send(from, reliable, &data);
                } else if let (true, Some(at)) = (data.starts_with(b"pong"), data.get(4..20)) {
                    let at = u128::from_le_bytes(at.try_into()?);
                    answers[usize::from(reliable)]
                        .push(start.elapsed().as_micros().saturating_sub(at) as f64 / 1000.0);
                }
            }
        }
    }
    if to.is_some() {
        for (name, ms) in ["fast", "reliable"].iter().zip(&mut answers) {
            ms.sort_by(f64::total_cmp);
            let mid = ms.get(ms.len() / 2).copied().unwrap_or(f64::NAN);
            println!(
                "{name}: {} of {sent} answered, middle {mid:.1} ms",
                ms.len()
            );
        }
    }
    Ok(())
}

/// Set for the program that does the work, started by `supervise`: "1", or "2"
/// when it follows another one.
const WORKER: &str = "MISTRIA_TOGETHER_WORKER";

/// Is a game running?
#[derive(Default)]
struct GameWatch {
    /// The system has shown the game's process: from then on only that counts.
    by_name: bool,
}

impl GameWatch {
    /// The process, or, where the system is not asked or the game goes by another
    /// name, the file it keeps writing.
    fn on(&mut self) -> bool {
        let named = mistria_together::process::game_runs() == Some(true);
        self.by_name |= named;
        if self.by_name {
            return named;
        }
        let saved = mistria_together::install::saved_data_dir();
        paths::ipc_dirs(saved.as_deref(), None).iter().any(|d| {
            std::fs::metadata(d.join("game.json"))
                .and_then(|m| m.modified())
                .is_ok_and(|t| t.elapsed().is_ok_and(|e| e.as_secs() < 20))
        })
    }
}

/// End the worker: politely where that exists, so that it cleans up.
fn stop_worker(child: &mut std::process::Child) {
    #[cfg(unix)]
    {
        let _ = std::process::Command::new("kill")
            .arg(child.id().to_string())
            .status();
        for _ in 0..50 {
            if matches!(child.try_wait(), Ok(Some(_))) {
                return;
            }
            std::thread::sleep(std::time::Duration::from_millis(100));
        }
    }
    let _ = child.kill();
    let _ = child.wait();
}

/// An update has replaced this program: go on as the new one.
fn start_again() -> Result<()> {
    let exe = mistria_together::install::installed_exe().unwrap_or(std::env::current_exe()?);
    let mut new = std::process::Command::new(exe);
    new.args(std::env::args_os().skip(1));
    #[cfg(unix)]
    {
        use std::os::unix::process::CommandExt;
        Err(new.exec().into())
    }
    #[cfg(not(unix))]
    {
        new.spawn()?;
        Ok(())
    }
}

/// The companion only works while the game runs. This part waits for a game, does
/// nothing else, and starts the program that does the work.
///
/// Steam counts the game as running for as long as a program that opened it under
/// the game's number lives, closed connection or not: another reason for the work
/// to be a second process, which ends when the game does.
///
/// While the game runs it is started again however it ended: Steam's Stop button
/// ends it together with the game, and nobody could join if it stayed away.
fn supervise() -> Result<()> {
    use std::time::{Duration, Instant};
    const LOOK: Duration = Duration::from_secs(1);
    /// A game that restarts, or one look that missed it, does not count as gone.
    const GONE: Duration = Duration::from_secs(10);

    // Read once: a reinstall can replace the file under us.
    let exe = std::env::current_exe()?;
    // `play` starts one too, where the one from the login may have died.
    let Some(only) = mistria_together::install::only_supervisor() else {
        return Ok(());
    };
    let changed = || std::fs::metadata(&exe).and_then(|m| m.modified()).ok();
    let born = changed();
    let one_game = std::env::var_os(mistria_together::ONE_GAME).is_some();
    let mut game = GameWatch::default();
    let mut played = false;
    let mut download: Option<std::thread::JoinHandle<()>> = None;
    let updates = mistria_together::update::wanted();
    if updates {
        // The worker has its own log.
        mistria_together::log_to_file(mistria_together::install::log_file(Some("update")), true);
    }
    let mut turn = "1";
    let mut pause = LOOK;
    let mut seen = Instant::now();
    loop {
        if !game.on() {
            if played {
                // Now: the next game starts its log anew.
                played = false;
                let dirs = mistria_together::install::saved_data_dir()
                    .map_or_else(paths::data_dir_candidates, |d| vec![d]);
                mistria_together::report::keep_last_game(&dirs);
            }
            if updates && mistria_together::update::apply() {
                drop(only);
                return start_again();
            }
            // `play` or an installer has put another one in our place.
            if changed().is_some() && changed() != born {
                drop(only);
                return start_again();
            }
            // An update is downloaded to its end, or short games would never get one.
            let busy = download.as_ref().is_some_and(|d| !d.is_finished());
            if one_game && seen.elapsed() > GONE && !busy {
                return Ok(());
            }
            std::thread::sleep(LOOK);
            continue;
        }
        let started = Instant::now();
        seen = started;
        if updates && !played {
            download = Some(std::thread::spawn(mistria_together::update::prepare));
        }
        played = true;
        let child = std::process::Command::new(&exe)
            .args(std::env::args_os().skip(1))
            .env(WORKER, turn)
            .spawn();
        turn = "2";
        let mut let_go = false;
        if let Ok(mut child) = child {
            loop {
                if let Ok(Some(status)) = child.try_wait() {
                    let_go = status.code() == Some(mistria_together::steam::LET_GO);
                    break;
                }
                std::thread::sleep(LOOK);
                if game.on() {
                    seen = Instant::now();
                } else if seen.elapsed() > GONE {
                    stop_worker(&mut child);
                    let_go = true;
                    break;
                }
            }
        }
        if let_go {
            pause = LOOK;
            continue;
        }
        // One that cannot even start is not asked every second for ever.
        pause = if started.elapsed() > Duration::from_secs(60) {
            LOOK
        } else {
            (pause * 2).min(Duration::from_secs(30))
        };
        std::thread::sleep(pause);
    }
}

fn main() -> Result<()> {
    let cli = Cli::parse();
    // Only the companion that opens Steam (see `steam::enable` below).
    if matches!(cli.command, Some(Command::Daemon))
        && cli.data_dir.is_none()
        && cli.instance.is_none()
        && std::env::var_os(WORKER).is_none()
    {
        return supervise();
    }
    match &cli.command {
        Some(Command::Play { command }) => return mistria_together::play::play(command),
        Some(Command::UpdatePrepare) => return mistria_together::update::new_prepare(),
        Some(Command::UpdateApply) => return mistria_together::update::new_apply(),
        _ => {}
    }
    work(cli)
}

#[tokio::main]
async fn work(cli: Cli) -> Result<()> {
    if let Some(Command::Relay { port }) = &cli.command {
        let hub = hub::Hub::start(
            SocketAddr::from(([0, 0, 0, 0], *port)),
            hub::HubConfig {
                password: cli.password.clone(),
                host_key: None,
            },
        )
        .await?;
        log!("relay listening on {} (TCP + UDP)", hub.tcp_addr);
        log!("host:   `relay` in the mod's settings file (docs/HELP.md): <this machine>:{port}");
        log!("guests: join <this machine>:{port} from the game's Multiplayer menu");
        wait_for_shutdown().await?;
        return Ok(());
    }

    if let Some(Command::SteamTest {
        to,
        invite,
        seconds,
    }) = &cli.command
    {
        return steam_test(to.as_deref(), invite.as_deref(), *seconds).await;
    }

    if let Some(Command::Logs) = &cli.command {
        let dirs = match cli
            .data_dir
            .clone()
            .or_else(mistria_together::install::saved_data_dir)
        {
            Some(d) => vec![d],
            None => paths::data_dir_candidates(),
        };
        let code = match mistria_together::report::write(&dirs, cli.instance.as_deref()) {
            Ok(path) => {
                println!(
                    "Wrote {}
Attach this file to your bug report. It holds no saves and no password.
Its logs name the addresses you hosted or joined.",
                    path.display()
                );
                0
            }
            Err(e) => {
                eprintln!("Could not write the report: {e:#}");
                1
            }
        };
        pause_if_double_clicked();
        std::process::exit(code);
    }

    if let Some(Command::Host { .. } | Command::Join { .. }) = &cli.command {
        // W6: a terminal session next to the background companion is what
        // broke sessions before. The game's menu does both now.
        eprintln!(
            "The host and join commands were removed in 1.4.\n\
             Host and join from the game: choose Multiplayer on the title screen.\n\
             To host through a relay server, set `relay` in the mod's settings file (docs/HELP.md)."
        );
        pause_if_double_clicked();
        std::process::exit(2);
    }

    let mode = match &cli.command {
        Some(Command::Daemon) => {
            // Not for test games or a second instance: they would act as the
            // player on Steam.
            if cli.data_dir.is_none() && cli.instance.is_none() {
                mistria_together::steam::enable();
                mistria_together::update::show();
            }
            mistria_together::log_to_file(
                mistria_together::install::log_file(cli.instance.as_deref()),
                std::env::var_os(WORKER).is_some_and(|w| w == "2"),
            );
            Mode::Menu
        }
        Some(Command::Uninstall) => run_setup(false),
        Some(Command::Install) | None => {
            if let Some(dir) = &cli.data_dir {
                if let Err(e) = mistria_together::install::save_data_dir(dir) {
                    eprintln!("could not remember --data-dir: {e:#}");
                }
            }
            run_setup(true)
        }
        Some(Command::Relay { .. })
        | Some(Command::Logs)
        | Some(Command::Host { .. })
        | Some(Command::Join { .. })
        | Some(Command::Play { .. })
        | Some(Command::UpdatePrepare)
        | Some(Command::UpdateApply)
        | Some(Command::SteamTest { .. }) => unreachable!(),
    };

    // The background companion has no arguments: use the folder `install --data-dir` saved.
    let data_dir = cli.data_dir.clone().or_else(|| {
        matches!(cli.command, Some(Command::Daemon))
            .then(mistria_together::install::saved_data_dir)
            .flatten()
    });
    let ipc_dirs = paths::ipc_dirs(data_dir.as_deref(), cli.instance.as_deref());
    if ipc_dirs.is_empty() {
        bail!("could not work out where Fields of Mistria keeps its data; pass --data-dir");
    }
    if let Some(dir) = &data_dir {
        if !dir.is_dir() {
            log!(
                "note: {} does not exist yet - waiting for the game to create it",
                dir.display()
            );
        }
    }

    log!("Mistria Together companion {}", env!("CARGO_PKG_VERSION"));
    let companion = match Companion::start(Options {
        mode: mode.clone(),
        password: cli.password.clone(),
        ipc_dirs,
        rescan: data_dir.is_none().then(|| cli.instance.clone()),
    })
    .await
    {
        Ok(c) => c,
        Err(e) => {
            eprintln!("error: {e}");
            std::process::exit(1);
        }
    };
    log!("waiting for the game; host or join from its Multiplayer menu");

    wait_for_shutdown().await?;
    log!("shutting down");
    companion.stop();
    Ok(())
}

/// Ctrl+C, and on Unix also SIGTERM (systemctl stop, pkill), so the exchange
/// folder is cleaned up and the game does not see a stale companion.
async fn wait_for_shutdown() -> std::io::Result<()> {
    #[cfg(unix)]
    {
        let mut term = tokio::signal::unix::signal(tokio::signal::unix::SignalKind::terminate())?;
        tokio::select! {
            r = tokio::signal::ctrl_c() => r,
            _ = term.recv() => Ok(()),
        }
    }
    #[cfg(not(unix))]
    {
        tokio::signal::ctrl_c().await
    }
}
