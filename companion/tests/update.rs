//! An update from the download to the replaced program, with a release, a MOMI
//! and a game folder of the test's own.
#![cfg(target_os = "linux")]

use sha2::{Digest, Sha256};
use std::io::Write;
use std::os::unix::fs::PermissionsExt;
use std::path::{Path, PathBuf};
use std::process::{Child, Command, Stdio};
use std::time::{Duration, Instant};

const PROGRAM: &str = env!("CARGO_BIN_EXE_mistria-together");
const GAME: &str = "mtupdategame";

struct Stop(Child);

impl Drop for Stop {
    fn drop(&mut self) {
        let _ = Command::new("kill").arg(self.0.id().to_string()).status();
        std::thread::sleep(Duration::from_millis(200));
        let _ = self.0.kill();
        let _ = self.0.wait();
    }
}

struct Pc {
    dir: tempfile::TempDir,
}

fn wait_for(what: &str, pc: &Pc, secs: u64, done: impl Fn() -> bool) {
    let start = Instant::now();
    while !done() {
        let log = std::fs::read_to_string(pc.ours().join("companion_update.log"));
        assert!(
            start.elapsed() < Duration::from_secs(secs),
            "no {what}\n{}",
            log.unwrap_or_default()
        );
        std::thread::sleep(Duration::from_millis(100));
    }
}

fn script(path: &Path, text: &str) {
    std::fs::write(path, text).unwrap();
    std::fs::set_permissions(path, std::fs::Permissions::from_mode(0o755)).unwrap();
}

impl Pc {
    /// The mod installed, and release 99.0.0 published. `checksum`: of the
    /// download, or a wrong one.
    fn new(momi: &str, right_checksum: bool) -> Pc {
        let pc = Pc {
            dir: tempfile::tempdir().unwrap(),
        };
        std::fs::create_dir_all(pc.ours()).unwrap();
        std::fs::copy(PROGRAM, pc.program()).unwrap();
        let mods = pc.game().join("mods/mt");
        std::fs::create_dir_all(&mods).unwrap();
        std::fs::write(mods.join("manifest.toml"), "name = \"Mistria Together\"\n").unwrap();
        std::fs::write(pc.game().join("Maybe.toml"), "").unwrap();
        std::fs::write(pc.game().join("assets.zip"), "old").unwrap();
        script(&pc.path("momi"), momi);

        let package = pc.path("package/MistriaTogether");
        std::fs::create_dir_all(package.join("mt")).unwrap();
        std::fs::write(
            package.join("mt/manifest.toml"),
            "name = \"Mistria Together\"\nversion = \"99.0.0\"\n",
        )
        .unwrap();
        std::fs::copy(PROGRAM, package.join("mistria-together")).unwrap();
        // The same program, told apart by its end.
        std::fs::OpenOptions::new()
            .append(true)
            .open(package.join("mistria-together"))
            .unwrap()
            .write_all(b"new")
            .unwrap();
        let archive = pc.path("release.tar.gz");
        let packed = Command::new("tar")
            .arg("czf")
            .arg(&archive)
            .arg("-C")
            .arg(pc.path("package"))
            .arg("MistriaTogether")
            .status();
        assert!(packed.unwrap().success());
        let mut sum: String = Sha256::digest(std::fs::read(&archive).unwrap())
            .iter()
            .map(|b| format!("{b:02x}"))
            .collect();
        if !right_checksum {
            sum = "0".repeat(64);
        }
        let release = serde_json::json!({ "tag_name": "v99.0.0", "assets": [{
            "name": "MistriaTogether-linux.tar.gz",
            "browser_download_url": format!("file://{}", archive.display()),
            "digest": format!("sha256:{sum}"),
        }]});
        std::fs::write(pc.path("latest.json"), release.to_string()).unwrap();
        pc
    }

    fn path(&self, name: &str) -> PathBuf {
        self.dir.path().join(name)
    }

    fn ours(&self) -> PathBuf {
        self.path("home/.local/share/mistria-together")
    }

    fn program(&self) -> PathBuf {
        self.ours().join("mistria-together")
    }

    fn game(&self) -> PathBuf {
        self.path("home/.local/share/Steam/steamapps/common/Fields of Mistria")
    }

    fn is_new(&self) -> bool {
        std::fs::read(self.program()).is_ok_and(|b| b.ends_with(b"new"))
    }

    fn version_in_mods(&self) -> String {
        std::fs::read_to_string(self.game().join("mods/mt/manifest.toml")).unwrap_or_default()
    }

    /// The release that the player is told to install.
    fn by_hand(&self) -> String {
        std::fs::read_to_string(self.ours().join("update/by-hand")).unwrap_or_default()
    }

    fn log(&self) -> String {
        std::fs::read_to_string(self.ours().join("companion_update.log")).unwrap_or_default()
    }

    fn helper(&self, game: &str) -> Stop {
        Stop(
            Command::new(self.program())
                .arg("daemon")
                .env("HOME", self.path("home"))
                .env_remove("XDG_DATA_HOME")
                .env_remove("XDG_CONFIG_HOME")
                .env("MISTRIA_TOGETHER_STEAM", "off")
                .env("MISTRIA_TOGETHER_BEACON_PORT", "27996")
                .env("MISTRIA_TOGETHER_GAME_PROCESS", game)
                .env(
                    "MISTRIA_TOGETHER_UPDATE_URL",
                    format!("file://{}", self.path("latest.json").display()),
                )
                .env("MISTRIA_TOGETHER_MOMI", self.path("momi"))
                .stdout(Stdio::null())
                .stderr(Stdio::null())
                .spawn()
                .unwrap(),
        )
    }

    /// A process with the game's name.
    fn play(&self, name: &str) -> Stop {
        let (program, source) = (self.path(name), self.path("game.c"));
        if !program.exists() {
            std::fs::write(
                &source,
                "#include <unistd.h>\nint main(void) { sleep(600); return 0; }\n",
            )
            .unwrap();
            let built = Command::new("cc")
                .arg("-o")
                .args([&program, &source])
                .status();
            assert!(built.unwrap().success(), "a C compiler is needed");
        }
        Stop(Command::new(&program).spawn().unwrap())
    }
}

#[test]
fn an_update_goes_in_when_the_game_is_closed() {
    let pc = Pc::new("#!/bin/sh\nsleep 0.1\necho modded > assets.zip\n", true);
    let name = format!("{GAME}1");
    let _helper = pc.helper(&name);
    let game = pc.play(&name);
    wait_for("download", &pc, 20, || pc.log().contains("99.0.0 is ready"));
    std::thread::sleep(Duration::from_secs(2));
    assert!(!pc.is_new() && !pc.version_in_mods().contains("99"));
    assert_eq!(std::fs::read(pc.game().join("assets.zip")).unwrap(), b"old");
    drop(game);
    wait_for("installation", &pc, 30, || {
        pc.log().contains("99.0.0 is installed")
    });
    assert!(pc.is_new() && pc.version_in_mods().contains("99.0.0"));
    assert_eq!(
        std::fs::read(pc.game().join("assets.zip")).unwrap(),
        b"modded\n"
    );
    // The new program goes on by itself, for the next game.
    let _game = pc.play(&name);
    wait_for("the next game's helper", &pc, 20, || {
        // It starts a log of its own and keeps the one before.
        ["companion.log", "companion.log.old"].iter().all(|f| {
            std::fs::read_to_string(pc.ours().join(f))
                .is_ok_and(|l| l.contains("waiting for the game"))
        })
    });
}

/// What Steam runs with `play %command%` as launch options.
fn play(pc: &Pc) -> std::process::Output {
    play_with(pc, &[])
}

fn play_with(pc: &Pc, more: &[(&str, &str)]) -> std::process::Output {
    Command::new(pc.program())
        .envs(more.iter().copied())
        .args(["play", "sh", "-c"])
        .arg("cat \"$1\"; echo \"$2\"; exit 7")
        .args(["game", "assets.zip", "-window --help"])
        .current_dir(pc.game())
        .env("HOME", pc.path("home"))
        .env_remove("XDG_DATA_HOME")
        .env_remove("XDG_CONFIG_HOME")
        .env_remove("DBUS_SESSION_BUS_ADDRESS")
        .env("LD_PRELOAD", "/nowhere/gameoverlayrenderer.so")
        .env("MISTRIA_TOGETHER_GAME_PROCESS", format!("{GAME}4"))
        .env(
            "MISTRIA_TOGETHER_UPDATE_URL",
            format!("file://{}", pc.path("latest.json").display()),
        )
        .env("MISTRIA_TOGETHER_MOMI", pc.path("momi"))
        .output()
        .unwrap()
}

#[test]
fn play_updates_before_the_game_starts() {
    let pc = Pc::new("#!/bin/sh\nsleep 0.1\necho modded > assets.zip\n", true);
    let out = play(&pc);
    let said = String::from_utf8_lossy(&out.stdout);
    assert!(said.ends_with("modded\n-window --help\n"), "{said}");
    assert_eq!(out.status.code(), Some(7), "the game's own end");
    assert!(pc.is_new() && pc.version_in_mods().contains("99.0.0"));
}

#[test]
fn play_starts_the_game_when_the_update_fails() {
    for (momi, checksum) in [("#!/bin/sh\nexit 1\n", true), ("#!/bin/sh\n", false)] {
        let pc = Pc::new(momi, checksum);
        let out = play(&pc);
        assert_eq!(out.status.code(), Some(7));
        assert!(String::from_utf8_lossy(&out.stdout).ends_with("old-window --help\n"));
        assert!(!pc.is_new());
    }
    // Offline.
    let pc = Pc::new("#!/bin/sh\n", true);
    std::fs::remove_file(pc.path("latest.json")).unwrap();
    assert_eq!(play(&pc).status.code(), Some(7));
}

#[test]
fn play_waits_for_an_installation_that_is_going_on() {
    let pc = Pc::new("#!/bin/sh\nsleep 3\necho modded > assets.zip\n", true);
    std::thread::scope(|s| {
        let first = s.spawn(|| play(&pc));
        wait_for("installation", &pc, 20, || {
            std::fs::read_to_string(pc.ours().join("companion_play.log"))
                .is_ok_and(|l| l.contains("installing"))
        });
        let second = play(&pc);
        for out in [second, first.join().unwrap()] {
            assert!(String::from_utf8_lossy(&out.stdout).ends_with("modded\n-window --help\n"));
        }
    });
}

#[test]
fn a_failed_update_leaves_the_program_and_stops_trying() {
    let pc = Pc::new("#!/bin/sh\necho broken\nexit 1\n", true);
    let name = format!("{GAME}2");
    let _helper = pc.helper(&name);
    for n in 1..=3 {
        let game = pc.play(&name);
        wait_for("download", &pc, 20, || {
            pc.log().matches("99.0.0 is ready").count() == n
        });
        drop(game);
        wait_for("failure", &pc, 30, || {
            pc.log().matches("was not installed").count() == n
        });
        assert!(!pc.is_new());
    }
    let _game = pc.play(&name);
    wait_for("the end of trying", &pc, 20, || {
        pc.log().contains("use its installer")
    });
    assert_eq!(pc.by_hand(), "99.0.0", "the game tells the player");
}

#[test]
fn an_update_that_would_switch_mods_on_is_left_to_the_player() {
    let pc = Pc::new("#!/bin/sh\necho modded > assets.zip\n", true);
    std::fs::create_dir_all(pc.game().join("mods/another")).unwrap();
    let profiles = serde_json::json!({ "currentProfile": "Default", "profiles": {
        "Default": { "enabledMods": ["mt"] } } });
    let file = pc.game().join("mods/momi_profiles.json");
    std::fs::write(&file, profiles.to_string()).unwrap();
    assert_eq!(play(&pc).status.code(), Some(7), "the game starts");
    assert!(!pc.is_new() && pc.by_hand() == "99.0.0");
    // Switched on again: nothing in the way.
    std::fs::remove_dir_all(pc.game().join("mods/another")).unwrap();
    play(&pc);
    assert!(pc.is_new());
}

#[test]
fn a_momi_that_never_ends_does_not_keep_the_game_from_starting() {
    let pc = Pc::new("#!/bin/sh\nexec sleep 600\n", true);
    let start = Instant::now();
    let out = play_with(&pc, &[("MISTRIA_TOGETHER_MOMI_SECONDS", "2")]);
    assert_eq!(out.status.code(), Some(7));
    assert!(start.elapsed() < Duration::from_secs(60) && !pc.is_new());
}

#[test]
fn a_download_with_another_checksum_is_never_run() {
    let pc = Pc::new("#!/bin/sh\necho modded > assets.zip\n", false);
    let name = format!("{GAME}3");
    let _helper = pc.helper(&name);
    let game = pc.play(&name);
    wait_for("refusal", &pc, 20, || {
        pc.log().contains("could not be downloaded")
    });
    drop(game);
    std::thread::sleep(Duration::from_secs(3));
    assert!(!pc.is_new() && !pc.log().contains("installing"));
}
