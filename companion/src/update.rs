//! Automatic updates. While the game runs a newer release is downloaded; when the
//! game has ended the new program puts itself, the mod and, through MOMI's own
//! command line program, the game's scripts in place.
//!
//! Downloads come from the project's and MOMI's releases on GitHub over HTTPS, and
//! only a file with the published (MOMI: the built-in) SHA-256 is ever opened.

use anyhow::{anyhow, bail, ensure, Context, Result};
use sha2::{Digest, Sha256};
use std::path::{Path, PathBuf};
use std::process::{Command, Stdio};
use std::sync::atomic::{AtomicBool, Ordering};
use std::time::{Duration, Instant};

use crate::install;

const LATEST: &str = "https://api.github.com/repos/RobertFrank06/mistria-together/releases/latest";
/// Tests: another place for the release's description, and another MOMI.
const LATEST_ENV: &str = "MISTRIA_TOGETHER_UPDATE_URL";
const MOMI_ENV: &str = "MISTRIA_TOGETHER_MOMI";
const MOMI_SECONDS_ENV: &str = "MISTRIA_TOGETHER_MOMI_SECONDS";
/// Tries for one release before it is left to the player.
const TRIES: usize = 3;

#[cfg(windows)]
const PACKAGE: &str = "MistriaTogether-windows.zip";
#[cfg(target_os = "macos")]
const PACKAGE: &str = "MistriaTogether-macos.tar.gz";
#[cfg(not(any(windows, target_os = "macos")))]
const PACKAGE: &str = "MistriaTogether-linux.tar.gz";

/// The MOMI that this release was tested with: file and SHA-256.
const MOMI_RELEASE: &str =
    "https://github.com/Garethp/Mods-of-Mistria-Installer/releases/download/v0.19.1/";
#[cfg(windows)]
const MOMI: (&str, &str) = (
    "ModsOfMistriaInstaller-cli.exe",
    "de03a87fc6c69cb5c6910a4ba6deb907252a399c5112c57dc759621b52cb9dd7",
);
#[cfg(all(target_os = "macos", target_arch = "aarch64"))]
const MOMI: (&str, &str) = (
    "ModsOfMistriaInstaller-cli-osx-arm64.zip",
    "2b1cfd1d3512c18935d47ef1db5dc57163f65500d82935d0f2534fa1cfb0ba84",
);
#[cfg(all(target_os = "macos", not(target_arch = "aarch64")))]
const MOMI: (&str, &str) = (
    "ModsOfMistriaInstaller-cli-osx-x64.zip",
    "b96711bef0d708d0c43ed3aec652a715856a5f1026b34d329b9ab1e25977dad5",
);
#[cfg(not(any(windows, target_os = "macos")))]
const MOMI: (&str, &str) = (
    "ModsOfMistriaInstaller-cli-linux",
    "42e1a2ec0b12db7792984dcec6a46efec6ef60fe79602e10011b8b28b79c2d44",
);

struct Release {
    version: String,
    url: String,
    sha256: String,
}

fn folder() -> Result<PathBuf> {
    Ok(install::install_dir()?.join("update"))
}

/// Only the installed program updates itself, not one started from a download.
pub fn wanted() -> bool {
    let me = std::env::current_exe().and_then(|p| p.canonicalize()).ok();
    let installed = install::installed_exe().and_then(|p| p.canonicalize().ok());
    me.is_some() && me == installed && !switched_off()
}

/// `auto_update` in the mod's settings file.
fn switched_off() -> bool {
    install::saved_data_dir()
        .map_or_else(crate::paths::data_dir_candidates, |d| vec![d])
        .iter()
        .filter_map(|d| {
            std::fs::read(d.join("mod_data/mistria_together/mistria_together.json")).ok()
        })
        .filter_map(|b| serde_json::from_slice::<serde_json::Value>(&b).ok())
        .any(|v| v["auto_update"] == false)
}

fn numbers(version: &str) -> Option<Vec<u32>> {
    let parts: Option<Vec<u32>> = version.split('.').map(|p| p.parse().ok()).collect();
    parts.filter(|p| p.len() == 3)
}

fn newest(description: &[u8]) -> Result<Option<Release>> {
    let v: serde_json::Value = serde_json::from_slice(description)?;
    let version = v["tag_name"].as_str().unwrap_or("").trim_start_matches('v');
    let there = numbers(version).ok_or_else(|| anyhow!("no version in the answer"))?;
    if Some(there) <= numbers(env!("CARGO_PKG_VERSION")) {
        return Ok(None);
    }
    let asset = v["assets"]
        .as_array()
        .into_iter()
        .flatten()
        .find(|a| a["name"] == PACKAGE)
        .ok_or_else(|| anyhow!("{version} has no {PACKAGE}"))?;
    let text = |key: &str| asset[key].as_str().unwrap_or("").to_owned();
    let sha256 = text("digest").trim_start_matches("sha256:").to_owned();
    ensure!(sha256.len() == 64, "{version} has no checksum");
    Ok(Some(Release {
        version: version.to_owned(),
        url: text("browser_download_url"),
        sha256,
    }))
}

/// A program of the system or of ours. Steam's own libraries, which `play` is
/// started with, are not for it.
fn command(program: impl AsRef<std::ffi::OsStr>) -> Command {
    let mut c = Command::new(program);
    c.env_remove("LD_PRELOAD")
        .env_remove("LD_LIBRARY_PATH")
        .stdin(Stdio::null());
    c
}

/// Seconds that one download may take: little while the player waits for the game.
const HURRY_ENV: &str = "MISTRIA_TOGETHER_UPDATE_SECONDS";
static HURRY: AtomicBool = AtomicBool::new(false);

fn hurry() -> Option<u32> {
    let told = std::env::var(HURRY_ENV).ok().and_then(|s| s.parse().ok());
    told.or(HURRY.load(Ordering::Relaxed).then_some(60))
}

/// Only one program prepares, and one installs, at a time.
fn lock(name: &str) -> Result<std::fs::File> {
    let dir = install::install_dir()?;
    std::fs::create_dir_all(&dir)?;
    Ok(std::fs::File::create(dir.join(name))?)
}

/// `play`: the player waits. A newer release goes in now if it is here soon.
pub fn before_game() {
    HURRY.store(true, Ordering::Relaxed);
    // One that is being installed must be done before the game reads its files.
    let Ok(busy) = lock("update-apply.lock") else {
        return;
    };
    if busy.lock().is_err() {
        return;
    }
    drop(busy);
    if ready().is_none() {
        prepare();
    }
    if let Some(version) = ready() {
        println!("Installing Mistria Together {version}. The game starts in a moment.");
        if cfg!(target_os = "linux") {
            let _ = command("notify-send")
                .args(["-a", "Mistria Together", "Mistria Together"])
                .arg(format!(
                    "Installing version {version}. The game starts in a moment."
                ))
                .stdout(Stdio::null())
                .stderr(Stdio::null())
                .status();
        }
        apply();
    }
}

/// curl comes with Windows 10, macOS and every desktop Linux.
fn curl(url: &str, seconds: u32) -> Command {
    let mut c = command("curl");
    c.args(["-fsSL", "-A", "mistria-together", "--max-time"])
        .arg(seconds.to_string())
        .arg(url)
        .stderr(Stdio::null());
    c
}

fn sha256(path: &Path) -> Result<String> {
    let mut hash = Sha256::new();
    std::io::copy(&mut std::fs::File::open(path)?, &mut hash)?;
    Ok(hash.finalize().iter().map(|b| format!("{b:02x}")).collect())
}

/// Download to `dest`, which exists only with the right content.
fn fetch(url: &str, expected: &str, dest: &Path) -> Result<()> {
    if sha256(dest).is_ok_and(|s| s == expected) {
        return Ok(());
    }
    let part = dest.with_extension("part");
    let dir = dest.parent().context("no folder")?;
    // Only plain names: Windows' own curl and tar may not understand every folder.
    let ok = curl(url, hurry().unwrap_or(1800))
        .current_dir(dir)
        .arg("-o")
        .arg(part.file_name().context("no name")?)
        .status();
    let checked = ok.is_ok_and(|s| s.success()) && sha256(&part)? == expected;
    if !checked {
        let _ = std::fs::remove_file(&part);
        bail!("{url} could not be downloaded whole");
    }
    install::rename(&part, dest)?;
    Ok(())
}

/// tar on Windows and macOS reads zip files too. `dir` is the archive's folder or in it.
fn unpack(archive: &Path, dir: &Path) -> Result<()> {
    std::fs::create_dir_all(dir)?;
    let here = archive.parent().context("no folder")?;
    let inner = dir.strip_prefix(here)?;
    // Another tar in the PATH may not know zip.
    let program = std::env::var_os("SystemRoot")
        .map(|r| Path::new(&r).join("System32").join("tar.exe"))
        .filter(|p| cfg!(windows) && p.is_file())
        .unwrap_or_else(|| "tar".into());
    let mut tar = command(program);
    tar.current_dir(here)
        .arg("-xf")
        .arg(archive.file_name().context("no name")?);
    if !inner.as_os_str().is_empty() {
        tar.arg("-C").arg(inner);
    }
    let tar = tar.status()?;
    ensure!(tar.success(), "could not unpack {}", archive.display());
    Ok(())
}

/// The program of the release that waits in `update`.
fn new_program(version: &str) -> Result<PathBuf> {
    let dir = folder()?.join(version).join("MistriaTogether");
    Ok(dir.join(install::exe_name()))
}

/// While the game runs: get a newer release ready.
pub fn prepare() {
    match try_prepare() {
        Ok(Some(version)) => {
            crate::log!("update: {version} is ready and goes in when the game is closed")
        }
        Ok(None) => {}
        Err(e) => crate::log!("update: {e:#}"),
    }
}

fn try_prepare() -> Result<Option<String>> {
    let url = std::env::var(LATEST_ENV).unwrap_or_else(|_| LATEST.into());
    let one = lock("update-prepare.lock")?;
    if one.try_lock().is_err() {
        return Ok(None);
    }
    let answer = curl(&url, if hurry().is_some() { 5 } else { 30 })
        .output()
        .context("curl")?;
    ensure!(answer.status.success(), "GitHub did not answer");
    let dir = folder()?;
    let Some(new) = newest(&answer.stdout)? else {
        // What an earlier update left.
        let _ = std::fs::remove_dir_all(&dir);
        return Ok(None);
    };
    let by_hand = dir.join("by-hand");
    if tries(&new.version) >= TRIES {
        std::fs::write(&by_hand, &new.version)?;
        bail!("{} could not be installed: use its installer", new.version);
    }
    let program = new_program(&new.version)?;
    if !program.is_file() {
        std::fs::create_dir_all(&dir)?;
        let archive = dir.join(PACKAGE);
        fetch(&new.url, &new.sha256, &archive)?;
        // Unpacked beside its place, so that a half unpacked one is never run.
        let stage = dir.join("unpacking");
        let _ = std::fs::remove_dir_all(&stage);
        unpack(&archive, &stage)?;
        let place = dir.join(&new.version);
        let _ = std::fs::remove_dir_all(&place);
        install::rename(&stage, &place)?;
        let _ = std::fs::remove_file(&archive);
    }
    // The new release knows which MOMI it needs.
    let mut get_ready = command(&program);
    if let Some(seconds) = hurry() {
        get_ready.env(HURRY_ENV, seconds.to_string());
    }
    let ok = get_ready.arg("update-prepare").status()?;
    if ok.code() == Some(BY_HAND) {
        std::fs::write(&by_hand, &new.version)?;
    } else {
        let _ = std::fs::remove_file(&by_hand);
    }
    ensure!(ok.success(), "{} could not get ready", new.version);
    std::fs::write(dir.join("ready"), &new.version)?;
    Ok(Some(new.version))
}

fn tries(version: &str) -> usize {
    let file = folder().map(|d| d.join(format!("tries-{version}")));
    file.and_then(|f| Ok(std::fs::read(f)?.len())).unwrap_or(0)
}

/// The release that goes in when the game is closed.
pub fn ready() -> Option<String> {
    newer_in("ready")
}

/// The version in this file of the update folder, if it is newer than this program.
fn newer_in(name: &str) -> Option<String> {
    let version = std::fs::read_to_string(folder().ok()?.join(name)).ok()?;
    (numbers(&version) > numbers(env!("CARGO_PKG_VERSION"))).then_some(version)
}

static SHOW: AtomicBool = AtomicBool::new(false);

/// This companion serves the installed game: tell it about updates.
pub fn show() {
    SHOW.store(true, Ordering::Relaxed);
}

/// `ready`, for the game's menu.
pub fn shown() -> Option<String> {
    SHOW.load(Ordering::Relaxed).then(ready).flatten()
}

/// A newer release that cannot go in by itself: the player has to install it.
pub fn shown_by_hand() -> Option<String> {
    let show = SHOW.load(Ordering::Relaxed) && ready().is_none();
    show.then(|| newer_in("by-hand")).flatten()
}

/// The game is closed: put the release in place that is ready. True: this program
/// has been replaced.
pub fn apply() -> bool {
    if ready().is_none() {
        return false;
    }
    let Ok(one) = lock("update-apply.lock") else {
        return false;
    };
    // Whoever waited here finds nothing left to do.
    if one.lock().is_err() {
        return false;
    }
    let Some(version) = ready() else {
        return false;
    };
    crate::log!("update: installing {version}");
    let done = (|| -> Result<()> {
        let dir = folder()?;
        // Counted before: one that hangs or crashes counts too.
        let mut count = std::fs::OpenOptions::new()
            .create(true)
            .append(true)
            .open(dir.join(format!("tries-{version}")))?;
        std::io::Write::write_all(&mut count, b"x")?;
        std::fs::remove_file(dir.join("ready"))?;
        let out = command(new_program(&version)?)
            .arg("update-apply")
            .output()?;
        ensure!(
            out.status.success(),
            "{}",
            String::from_utf8_lossy(&out.stderr).trim()
        );
        Ok(())
    })();
    match &done {
        Ok(()) => crate::log!("update: {version} is installed"),
        Err(e) => crate::log!("update: {version} was not installed: {e:#}"),
    }
    done.is_ok()
}

/// MOMI's command line program, downloaded once.
fn momi() -> Result<PathBuf> {
    if let Some(path) = std::env::var_os(MOMI_ENV) {
        return Ok(path.into());
    }
    let (name, sum) = MOMI;
    let dir = install::install_dir()?.join("momi").join(&sum[..12]);
    std::fs::create_dir_all(&dir)?;
    let file = dir.join(name);
    fetch(&format!("{MOMI_RELEASE}{name}"), sum, &file)?;
    let program = if name.ends_with(".zip") {
        unpack(&file, &dir)?;
        std::fs::read_dir(&dir)?
            .flatten()
            .map(|e| e.path())
            .find(|p| {
                let name = p.file_name().unwrap_or_default().to_string_lossy();
                name.starts_with("ModsOfMistriaInstaller") && !name.ends_with(".zip") && p.is_file()
            })
            .context("no program in MOMI's zip")?
    } else {
        file
    };
    #[cfg(unix)]
    {
        use std::os::unix::fs::PermissionsExt;
        std::fs::set_permissions(&program, std::fs::Permissions::from_mode(0o755))?;
    }
    ensure!(program.is_file(), "MOMI is not where it was expected");
    Ok(program)
}

/// What `update-prepare` ends with when only the player can install the release.
const BY_HAND: i32 = 3;

/// `update-prepare`, run by the release before this one.
pub fn new_prepare() -> Result<()> {
    let mods = install::our_mods_folder()?;
    if leaves_mods_out(&mods) {
        crate::log!("update: some mods are switched off in MOMI, which only its window can keep so: update by hand");
        std::process::exit(BY_HAND);
    }
    momi().map(|_| ())
}

/// `update-apply`: this program is the new one, started from its unpacked folder.
/// The program itself comes last: if anything fails the old one stays and tries again.
pub fn new_apply() -> Result<()> {
    let momi = momi()?;
    let mods = install::our_mods_folder()?;
    ensure!(
        !leaves_mods_out(&mods),
        "some mods are switched off in MOMI"
    );
    let (game, archive) = install::game_archive()?;
    ensure!(
        crate::process::game_runs() != Some(true),
        "the game is running"
    );
    install::install_mod_beside(&mods)?;
    let written = || std::fs::metadata(&archive).and_then(|m| m.modified()).ok();
    let before = written();
    let said = install::install_dir()?.join("momi.log");
    let mut momi = command(momi);
    momi.current_dir(&game).env("EXIT_ON_COMPLETE", "true");
    let ended = run_for(momi, momi_limit(), &said)?;
    // It also ends well when it did not find the game.
    let changed = written() != before;
    if !ended || !changed {
        let text = std::fs::read(&said).unwrap_or_default();
        let text = String::from_utf8_lossy(&text);
        let last: Vec<&str> = text.lines().rev().take(4).collect();
        bail!("MOMI: {}", last.join(" / "));
    }
    install::copy_self(&install::install_dir()?).map(|_| ())
}

/// MOMI needs seconds. One that waits for something would keep the game from starting.
fn momi_limit() -> Duration {
    let told = std::env::var(MOMI_SECONDS_ENV).ok();
    Duration::from_secs(told.and_then(|s| s.parse().ok()).unwrap_or(600))
}

/// Run a program, for `limit` at most; what it says goes into a file. True: it ended well.
fn run_for(mut program: Command, limit: Duration, said: &Path) -> Result<bool> {
    let mut child = program
        .stdout(std::fs::File::create(said)?)
        .stderr(Stdio::null())
        .spawn()?;
    let start = Instant::now();
    loop {
        if let Some(status) = child.try_wait()? {
            return Ok(status.success());
        }
        if start.elapsed() > limit {
            let _ = child.kill();
            let _ = child.wait();
            bail!("MOMI did not come to an end");
        }
        std::thread::sleep(Duration::from_millis(100));
    }
}

/// MOMI's window remembers which mods are switched on; its command line program
/// installs all that lie in the folder.
fn leaves_mods_out(mods: &Path) -> bool {
    let there = std::fs::read_dir(mods)
        .into_iter()
        .flatten()
        .flatten()
        .filter(|e| {
            let path = e.path();
            let hidden = e.file_name().to_string_lossy().starts_with('.');
            let packed = path.extension().is_some_and(|x| {
                ["zip", "rar", "7z"]
                    .iter()
                    .any(|k| x.eq_ignore_ascii_case(k))
            });
            !hidden && (path.is_dir() || packed)
        })
        .count();
    let Some(profiles) = std::fs::read(mods.join("momi_profiles.json"))
        .ok()
        .and_then(|b| serde_json::from_slice::<serde_json::Value>(&b).ok())
    else {
        // Never opened: nothing was switched off. Only this mod is sure, though.
        return there > 1;
    };
    let current = profiles["currentProfile"].as_str().unwrap_or("Default");
    let on = profiles["profiles"][current]["enabledMods"].as_array();
    on.map_or(0, Vec::len) < there
}

#[cfg(test)]
mod tests {
    use super::*;

    fn release(version: &str) -> Vec<u8> {
        serde_json::json!({ "tag_name": version, "assets": [
            { "name": "SHA256SUMS.txt" },
            { "name": PACKAGE, "browser_download_url": "https://x/y", "digest": format!("sha256:{}", "a".repeat(64)) },
        ]})
        .to_string()
        .into_bytes()
    }

    #[test]
    fn only_a_newer_release_counts() {
        let found = |v: &str| newest(&release(v)).map(|r| r.map(|r| r.version));
        assert_eq!(found("v99.0.10").unwrap().as_deref(), Some("99.0.10"));
        assert_eq!(found("v1.0.0").unwrap(), None);
        let same = concat!("v", env!("CARGO_PKG_VERSION"));
        assert_eq!(found(same).unwrap(), None);
        assert!(numbers("1.10.0") > numbers("1.9.9"));
        assert!(found("nonsense").is_err());
        assert!(newest(br#"{"tag_name":"v99.0.0","assets":[]}"#).is_err());
    }

    #[test]
    fn a_file_with_another_checksum_is_not_kept() {
        let dir = tempfile::tempdir().unwrap();
        let source = dir.path().join("source");
        std::fs::write(&source, "abc").unwrap();
        let root = if cfg!(windows) { "file:///" } else { "file://" };
        let url = format!("{root}{}", source.display()).replace('\\', "/");
        let dest = dir.path().join("dest");
        assert!(fetch(&url, &"0".repeat(64), &dest).is_err());
        assert!(!dest.exists() && !dest.with_extension("part").exists());
        let abc = "ba7816bf8f01cfea414140de5dae2223b00361a396177a9cb410ff61f20015ad";
        fetch(&url, abc, &dest).unwrap();
        assert_eq!(std::fs::read(&dest).unwrap(), b"abc");
    }

    #[cfg(windows)]
    #[test]
    fn windows_unpacks_a_zip() {
        let dir = tempfile::tempdir().unwrap();
        std::fs::write(dir.path().join("a.txt"), "abc").unwrap();
        let zip = dir.path().join("a.zip");
        let packed = Command::new("powershell")
            .args([
                "-NoProfile",
                "-Command",
                "Compress-Archive -Path a.txt -DestinationPath a.zip",
            ])
            .current_dir(dir.path())
            .status();
        assert!(packed.unwrap().success());
        unpack(&zip, &dir.path().join("out")).unwrap();
        assert_eq!(std::fs::read(dir.path().join("out/a.txt")).unwrap(), b"abc");
    }

    #[test]
    fn mods_switched_off_in_momi_are_noticed() {
        let dir = tempfile::tempdir().unwrap();
        let mods = dir.path();
        let on = |ids: &[&str]| {
            let text = serde_json::json!({ "currentProfile": "Default", "profiles": { "Default": { "enabledMods": ids } } });
            std::fs::write(mods.join("momi_profiles.json"), text.to_string()).unwrap();
        };
        std::fs::create_dir(mods.join("mt")).unwrap();
        assert!(!leaves_mods_out(mods));
        on(&["ours"]);
        assert!(!leaves_mods_out(mods));
        std::fs::create_dir(mods.join("other")).unwrap();
        assert!(leaves_mods_out(mods));
        on(&["ours", "other"]);
        assert!(!leaves_mods_out(mods));
    }
}
