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
    about = "Companion for the Mistria Together co-op mod.\n\nRun it without arguments once to set it up; after that, host and join from the game's Multiplayer menu (F9)."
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
    /// Removed in 1.4: host from the game's Multiplayer menu (F9).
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
    /// Set everything up: run in the background from now on (no window,
    /// starts when you log in) and hand the mod to MOMI. This is also what
    /// happens when the program is started without arguments.
    Install,
    /// Undo `install`.
    Uninstall,
    /// Run in the background mode `install` sets up: wait for the game and
    /// do what the player picks in its Multiplayer menu.
    Daemon,
    /// Write a ZIP with the logs for a bug report to your desktop (or
    /// downloads) folder. It holds no saves and no password; the logs name the
    /// addresses you hosted or joined.
    Logs,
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

#[tokio::main]
async fn main() -> Result<()> {
    let cli = Cli::parse();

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
        log!("host:   in the game: Multiplayer > Host > your farm > Host settings > Relay: <this machine>:{port}");
        log!("guests: join <this machine>:{port} from the game's Multiplayer menu");
        wait_for_shutdown().await?;
        return Ok(());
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
             Host and join from the game: open Multiplayer on the title screen or press F9.\n\
             To host through a relay server, set Relay in Multiplayer > Host > your farm > Host settings."
        );
        pause_if_double_clicked();
        std::process::exit(2);
    }

    let mode = match &cli.command {
        Some(Command::Daemon) => {
            mistria_together::log_to_file(mistria_together::install::log_file(
                cli.instance.as_deref(),
            ));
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
        | Some(Command::Join { .. }) => unreachable!(),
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
    log!("waiting for the game; host or join from its Multiplayer menu (F9)");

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
