//! One-step setup: keep the companion running in the background (started at
//! login, no window) and hand the mod to MOMI.

use anyhow::{anyhow, Context, Result};
use std::path::{Path, PathBuf};
use std::process::{Command, Stdio};

const MOD_DIR: &str = "mt";
const MOD_MANIFEST_NAME: &str = "name = \"Mistria Together\"";
#[allow(dead_code)]
const UNIT: &str = "mistria-together.service";
#[cfg(target_os = "linux")]
const PATH_UNIT: &str = "mistria-together.path";
#[allow(dead_code)]
const MAC_LABEL: &str = "io.github.robertfrank06.mistria-together";

fn home() -> Result<PathBuf> {
    std::env::var_os("HOME")
        .or_else(|| std::env::var_os("USERPROFILE"))
        .map(PathBuf::from)
        .ok_or_else(|| anyhow!("cannot find your home folder"))
}

/// Where the background copy of the companion lives.
pub fn install_dir() -> Result<PathBuf> {
    if cfg!(windows) {
        let local = std::env::var_os("LOCALAPPDATA")
            .map(PathBuf::from)
            .ok_or_else(|| anyhow!("LOCALAPPDATA is not set"))?;
        Ok(local.join("MistriaTogether"))
    } else if cfg!(target_os = "macos") {
        Ok(home()?.join("Library/Application Support/MistriaTogether"))
    } else {
        let base = std::env::var_os("XDG_DATA_HOME")
            .filter(|v| !v.is_empty())
            .map(PathBuf::from)
            .unwrap_or(home()?.join(".local/share"));
        Ok(base.join("mistria-together"))
    }
}

pub(crate) fn exe_name() -> &'static str {
    if cfg!(windows) {
        "mistria-together.exe"
    } else {
        "mistria-together"
    }
}

/// The background companion's log; each `--instance` has its own.
/// Held by the one supervising companion. A new one may wait for the one it replaces.
pub fn only_supervisor() -> Option<std::fs::File> {
    let dir = install_dir().ok()?;
    std::fs::create_dir_all(&dir).ok()?;
    let lock = std::fs::File::create(dir.join("supervisor.lock")).ok()?;
    for _ in 0..50 {
        if lock.try_lock().is_ok() {
            return Some(lock);
        }
        std::thread::sleep(std::time::Duration::from_millis(100));
    }
    None
}

pub fn log_file(instance: Option<&str>) -> Option<PathBuf> {
    let name = match instance {
        Some(i) if !i.is_empty() => format!("companion_{i}.log"),
        _ => "companion.log".into(),
    };
    install_dir().ok().map(|d| d.join(name))
}

fn run(cmd: &mut Command) -> bool {
    cmd.stdin(Stdio::null())
        .stdout(Stdio::null())
        .stderr(Stdio::null())
        .status()
        .map(|s| s.success())
        .unwrap_or(false)
}

/// On Windows a virus scanner holds a new file for a moment: try for a few seconds.
pub(crate) fn rename(from: &Path, to: &Path) -> std::io::Result<()> {
    let mut left = if cfg!(windows) { 50 } else { 0 };
    loop {
        match std::fs::rename(from, to) {
            Err(e) if left > 0 && e.kind() == std::io::ErrorKind::PermissionDenied => left -= 1,
            done => return done,
        }
        std::thread::sleep(std::time::Duration::from_millis(100));
    }
}

/// The folder Steam itself noted on Windows, wherever it was installed. Asked once.
fn registered_steam() -> Option<PathBuf> {
    static FOUND: std::sync::OnceLock<Option<PathBuf>> = std::sync::OnceLock::new();
    FOUND
        .get_or_init(|| {
            let out = Command::new("reg")
                .args(["query", "HKCU\\Software\\Valve\\Steam", "/v", "SteamPath"])
                .stdin(Stdio::null())
                .output()
                .ok()?;
            let path = steam_path_in(&String::from_utf8_lossy(&out.stdout));
            // `reg` prints letters outside English in the console's own encoding.
            path.filter(|p| p.is_dir()).or_else(|| {
                powershell_text("(Get-ItemProperty 'HKCU:\\Software\\Valve\\Steam').SteamPath")
                    .map(PathBuf::from)
            })
        })
        .clone()
}

/// What a PowerShell expression gives, whatever letters are in it: printed as numbers,
/// since each console has its own encoding.
fn powershell_text(expression: &str) -> Option<String> {
    let out = Command::new("powershell")
        .args(["-NoProfile", "-NonInteractive", "-Command"])
        .arg(format!(
            "[BitConverter]::ToString([Text.Encoding]::UTF8.GetBytes({expression}))"
        ))
        .stdin(Stdio::null())
        .output()
        .ok()?;
    text_from_numbers(&String::from_utf8_lossy(&out.stdout))
}

/// `53-74` is "St".
fn text_from_numbers(list: &str) -> Option<String> {
    let bytes: Option<Vec<u8>> = list
        .trim()
        .split('-')
        .map(|n| u8::from_str_radix(n, 16).ok())
        .collect();
    String::from_utf8(bytes?).ok()
}

/// The value in what `reg query` prints: `    SteamPath    REG_SZ    d:/games/steam`.
fn steam_path_in(text: &str) -> Option<PathBuf> {
    let line = text.lines().find(|l| l.trim().starts_with("SteamPath"))?;
    let path = line.split_once("REG_SZ")?.1.trim();
    (!path.is_empty()).then(|| PathBuf::from(path))
}

/// Where Steam may have put the game (not all of them exist).
pub(crate) fn game_folders() -> Vec<PathBuf> {
    let mut steam_roots: Vec<PathBuf> = Vec::new();
    if cfg!(windows) {
        for drive in ["C:", "D:", "E:", "F:"] {
            for p in [
                "Program Files (x86)\\Steam",
                "Program Files\\Steam",
                "SteamLibrary",
                "Steam",
            ] {
                steam_roots.push(PathBuf::from(format!("{drive}\\{p}")));
            }
        }
        steam_roots.extend(registered_steam());
    } else if let Ok(home) = home() {
        for p in [
            ".local/share/Steam",
            ".steam/steam",
            ".var/app/com.valvesoftware.Steam/.local/share/Steam",
            "snap/steam/common/.local/share/Steam",
            "Library/Application Support/Steam",
        ] {
            steam_roots.push(home.join(p));
        }
    }
    // Other Steam library folders (a second drive) are listed in Steam's own file.
    let mut libraries = Vec::new();
    for root in &steam_roots {
        if let Ok(text) = std::fs::read_to_string(root.join("steamapps/libraryfolders.vdf")) {
            libraries.extend(crate::paths::library_paths(&text));
        }
    }
    steam_roots.extend(libraries);
    steam_roots
        .into_iter()
        .map(|root| root.join("steamapps/common/Fields of Mistria"))
        .collect()
}

/// Folders MOMI reads mods from, most specific first.
fn mods_folders() -> Vec<PathBuf> {
    let mut out = Vec::new();
    for game in game_folders() {
        for name in ["mods", "Mods"] {
            out.push(game.join(name));
        }
    }
    if let Ok(home) = home() {
        out.push(home.join("mistria-mods"));
        out.push(home.join("Mistria-Mods"));
    }
    out.into_iter().filter(|p| p.is_dir()).collect()
}

fn install_mod_dir(source: &Path, mods: &Path) -> Result<()> {
    let manifest = source.join("manifest.toml");
    let manifest_text = std::fs::read_to_string(&manifest)
        .with_context(|| format!("missing bundled mod manifest at {}", manifest.display()))?;
    if !manifest_text.contains(MOD_MANIFEST_NAME) {
        return Err(anyhow!(
            "bundled mod manifest does not identify Mistria Together"
        ));
    }
    std::fs::create_dir_all(mods)?;
    let dest = mods.join(MOD_DIR);
    if dest.exists() {
        let old_manifest = std::fs::read_to_string(dest.join("manifest.toml"))
            .with_context(|| format!("refusing to replace unrelated folder {}", dest.display()))?;
        if !old_manifest.contains(MOD_MANIFEST_NAME) {
            return Err(anyhow!(
                "refusing to replace unrelated folder {}",
                dest.display()
            ));
        }
    }
    let stage = mods.join(".mt-staging");
    let backup = mods.join(".mt-previous");
    if stage.exists() {
        std::fs::remove_dir_all(&stage)?;
    }
    if let Err(error) = copy_tree(source, &stage) {
        // Do not leave a half-copied staging folder in the MOMI mods folder.
        let _ = std::fs::remove_dir_all(&stage);
        return Err(error);
    }
    if backup.exists() {
        std::fs::remove_dir_all(&backup)?;
    }
    if dest.exists() {
        rename(&dest, &backup)?;
    }
    if let Err(error) = rename(&stage, &dest) {
        if backup.exists() {
            let _ = std::fs::rename(&backup, &dest);
        }
        return Err(error.into());
    }
    if backup.exists() {
        std::fs::remove_dir_all(backup)?;
    }
    Ok(())
}

fn copy_tree(source: &Path, dest: &Path) -> Result<()> {
    std::fs::create_dir_all(dest)?;
    for entry in std::fs::read_dir(source)? {
        let entry = entry?;
        let path = entry.path();
        let target = dest.join(entry.file_name());
        if path.is_dir() {
            copy_tree(&path, &target)?;
        } else {
            std::fs::copy(path, target)?;
        }
    }
    Ok(())
}

fn place_mod(report: &mut Vec<String>) {
    let source = std::env::current_exe()
        .ok()
        .and_then(|e| e.parent().map(|p| p.join(MOD_DIR)))
        .filter(|p| p.is_dir());
    let Some(source) = source else {
        report.push("The extracted mod folder (mt) is not next to this program. Re-extract the complete release package.".into());
        return;
    };
    match mods_folders().into_iter().next() {
        Some(folder) => match install_mod_dir(&source, &folder) {
            Ok(()) => report.push(format!("Extracted mod installed to {}. Open MOMI and press Install.", folder.display())),
            Err(e) => report.push(format!("Could not install the mod to {}: {e}. Copy the extracted mt folder there and run MOMI.", folder.display())),
        },
        None => report.push(
            "Could not find your MOMI mods folder. Run MOMI once so it creates one, then copy the extracted mt folder there and press Install.".into(),
        ),
    }
}

/// The copy that runs in the background.
pub fn installed_exe() -> Option<PathBuf> {
    install_dir().ok().map(|d| d.join(exe_name()))
}

/// The folder MOMI reads this mod from.
pub(crate) fn our_mods_folder() -> Result<PathBuf> {
    mods_folders()
        .into_iter()
        .find(|m| {
            std::fs::read_to_string(m.join(MOD_DIR).join("manifest.toml"))
                .is_ok_and(|t| t.contains(MOD_MANIFEST_NAME))
        })
        .context("the mod is in no mods folder of MOMI")
}

/// The game's folder and the archive in it that MOMI writes to. On macOS both are
/// in the game's bundle.
pub(crate) fn game_archive() -> Result<(PathBuf, PathBuf)> {
    game_folders()
        .into_iter()
        .flat_map(|g| {
            let bundle = g.join("Fields of Mistria.app/Contents/Resources");
            [g, bundle]
        })
        .find(|g| g.join("Maybe.toml").is_file() && g.join("assets.zip").is_file())
        .map(|g| (g.clone(), g.join("assets.zip")))
        .context("the game was not found")
}

/// Put the mod that lies beside this program into `mods`.
pub(crate) fn install_mod_beside(mods: &Path) -> Result<()> {
    let me = std::env::current_exe()?;
    let source = me.parent().context("no folder")?.join(MOD_DIR);
    install_mod_dir(&source, mods)
}

pub(crate) fn copy_self(dir: &Path) -> Result<PathBuf> {
    std::fs::create_dir_all(dir).with_context(|| format!("cannot create {}", dir.display()))?;
    let dest = dir.join(exe_name());
    let me = std::env::current_exe()?;
    if me.canonicalize().ok() == dest.canonicalize().ok() {
        return Ok(dest);
    }
    // Stage beside the destination. On Windows rename cannot replace an
    // existing destination, so move it aside and restore it on failure.
    let tmp = dir.join(format!("{}.new", exe_name()));
    let mut old = dir.join(format!("{}.old", exe_name()));
    std::fs::copy(&me, &tmp).with_context(|| format!("cannot copy to {}", tmp.display()))?;
    if old.exists() && std::fs::remove_file(&old).is_err() {
        // Still running (a relay, on Windows): use another name.
        old = dir.join(format!("{}.{}.old", exe_name(), std::process::id()));
    }
    if dest.exists() {
        rename(&dest, &old)
            .with_context(|| format!("cannot stage old executable {}", dest.display()))?;
    }
    if let Err(error) = rename(&tmp, &dest) {
        if old.exists() {
            let _ = std::fs::rename(&old, &dest);
        }
        let _ = std::fs::remove_file(&tmp);
        return Err(error).with_context(|| format!("cannot replace {}", dest.display()));
    }
    // Fails on Windows while a relay still runs from it.
    let _ = std::fs::remove_file(old);
    // The copy keeps the download's quarantine mark, and macOS would then
    // refuse to start it at login without a word. The player has already
    // allowed this program: it is the one running.
    #[cfg(target_os = "macos")]
    let _ = std::process::Command::new("xattr")
        .args(["-d", "com.apple.quarantine"])
        .arg(&dest)
        .output();
    Ok(dest)
}

/// True for the argv of a plain companion daemon: `mistria-together ... daemon`
/// without `--instance` or `--data-dir` (either may come before or after
/// `daemon`). Those daemons are extra instances or the test rig's: left alone.
fn is_plain_daemon_argv(argv: &[String]) -> bool {
    let Some(first) = argv.first() else {
        return false;
    };
    let name = first.rsplit(['/', '\\']).next().unwrap_or(first);
    name.starts_with("mistria-together")
        && argv[1..].iter().any(|a| a == "daemon")
        && !argv[1..].iter().any(|a| {
            ["--instance", "--data-dir"]
                .iter()
                .any(|f| a == f || a.starts_with(&format!("{f}=")))
        })
}

/// Stops the user's plain daemons (not `--instance` ones, not this process).
#[cfg(target_os = "linux")]
fn stop_plain_daemons() {
    let Ok(dir) = std::fs::read_dir("/proc") else {
        return;
    };
    let me = std::process::id();
    for entry in dir.flatten() {
        let Some(pid) = entry
            .file_name()
            .to_str()
            .and_then(|n| n.parse::<u32>().ok())
        else {
            continue;
        };
        if pid == me {
            continue;
        }
        let Ok(raw) = std::fs::read(entry.path().join("cmdline")) else {
            continue;
        };
        let argv: Vec<String> = raw
            .split(|b| *b == 0)
            .filter(|p| !p.is_empty())
            .map(|p| String::from_utf8_lossy(p).into_owned())
            .collect();
        if is_plain_daemon_argv(&argv) {
            run(Command::new("kill").arg(pid.to_string()));
        }
    }
}

/// From lines of "<pid> <command line>", the plain daemons to stop (never a
/// relay or `me`).
fn windows_daemon_pids(list: &str, me: u32) -> Vec<u32> {
    list.lines()
        .filter_map(|line| {
            let (pid, command) = line.trim().split_once(' ')?;
            let pid: u32 = pid.parse().ok()?;
            // Split at spaces outside quotes.
            let mut quoted = false;
            let argv: Vec<String> = command
                .split(|c| {
                    quoted ^= c == '"';
                    c == ' ' && !quoted
                })
                .map(|a| a.replace('"', ""))
                .filter(|a| !a.is_empty())
                .collect();
            (pid != me && is_plain_daemon_argv(&argv)).then_some(pid)
        })
        .collect()
}

/// `stop_plain_daemons` for Windows (compiled everywhere, so it is checked).
fn stop_windows_daemons() {
    let query = format!(
        "Get-CimInstance Win32_Process -Filter \"Name='{}'\" | ForEach-Object {{ [Console]::WriteLine(\"$($_.ProcessId) $($_.CommandLine)\") }}",
        exe_name()
    );
    let Ok(out) = Command::new("powershell")
        .args(["-NoProfile", "-NonInteractive", "-Command", &query])
        .stdin(Stdio::null())
        .output()
    else {
        return;
    };
    let list = String::from_utf8_lossy(&out.stdout);
    for pid in windows_daemon_pids(&list, std::process::id()) {
        run(Command::new("taskkill").args(["/F", "/PID", &pid.to_string()]));
    }
}

#[cfg(target_os = "linux")]
fn autostart(exe: &Path, enable: bool, report: &mut Vec<String>) -> Result<()> {
    let config = std::env::var_os("XDG_CONFIG_HOME")
        .filter(|v| !v.is_empty())
        .map(PathBuf::from)
        .unwrap_or(home()?.join(".config"));
    let unit = config.join("systemd/user").join(UNIT);
    let desktop = config.join("autostart/mistria-together.desktop");
    let has_systemd = run(Command::new("systemctl").args(["--user", "show-environment"]));
    if !enable {
        if has_systemd {
            run(Command::new("systemctl").args(["--user", "disable", "--now", PATH_UNIT]));
            run(Command::new("systemctl").args(["--user", "disable", "--now", UNIT]));
        }
        let _ = std::fs::remove_file(&unit);
        let _ = std::fs::remove_file(unit.with_file_name(PATH_UNIT));
        let _ = std::fs::remove_file(&desktop);
        if has_systemd {
            run(Command::new("systemctl").args(["--user", "daemon-reload"]));
        } else {
            stop_plain_daemons();
        }
        return Ok(());
    }
    if has_systemd {
        std::fs::create_dir_all(unit.parent().unwrap())?;
        std::fs::write(
            &unit,
            format!(
                "[Unit]\nDescription=Mistria Together companion (co-op for Fields of Mistria)\n\n[Service]\nEnvironment=MISTRIA_TOGETHER_ONE_GAME=1\nExecStart=\"{}\" daemon\nRestart=on-failure\nRestartSec=2\n",
                exec_quote(&exe.display().to_string(), true)
            ),
        )?;
        // Up to 1.7.0 the service itself started at login and ran all day.
        run(Command::new("systemctl").args(["--user", "disable", "--now", UNIT]));
        let dirs = crate::paths::ipc_dirs(saved_data_dir().as_deref(), None);
        std::fs::write(unit.with_file_name(PATH_UNIT), path_unit(&dirs))?;
        run(Command::new("systemctl").args(["--user", "daemon-reload"]));
        // The start is for a game that is running now; without one it ends by itself.
        if !run(Command::new("systemctl").args(["--user", "enable", PATH_UNIT]))
            || !run(Command::new("systemctl").args(["--user", "restart", PATH_UNIT]))
            || !run(Command::new("systemctl").args(["--user", "start", UNIT]))
        {
            return Err(anyhow!(
                "systemctl could not start the service (try: systemctl --user status {UNIT})"
            ));
        }
        report.push("Helper installed. It starts with the game and ends with it.".into());
    } else {
        std::fs::create_dir_all(desktop.parent().unwrap())?;
        std::fs::write(
            &desktop,
            format!("[Desktop Entry]\nType=Application\nName=Mistria Together companion\nExec=\"{}\" daemon\nNoDisplay=true\nX-GNOME-Autostart-enabled=true\n", exec_quote(&exe.display().to_string(), false)),
        )?;
        stop_plain_daemons();
        Command::new(exe)
            .arg("daemon")
            .stdin(Stdio::null())
            .stdout(Stdio::null())
            .stderr(Stdio::null())
            .spawn()?;
        report.push(
            "Helper installed. It waits in the background and works only while the game runs."
                .into(),
        );
    }
    Ok(())
}

/// systemd watches the file with the game's sign of life and starts the companion
/// when a game writes it: nothing of ours runs before that.
#[cfg(target_os = "linux")]
fn path_unit(ipc_dirs: &[PathBuf]) -> String {
    let mut text = format!("[Unit]\nDescription=Starts the Mistria Together companion with the game\n\n[Path]\nUnit={UNIT}\n");
    for dir in ipc_dirs {
        let file = dir.join("game.json").display().to_string();
        text.push_str(&format!("PathChanged={}\n", file.replace('%', "%%")));
    }
    text.push_str("\n[Install]\nWantedBy=default.target\n");
    text
}

#[cfg(target_os = "macos")]
fn autostart(exe: &Path, enable: bool, report: &mut Vec<String>) -> Result<()> {
    let plist = home()?
        .join("Library/LaunchAgents")
        .join(format!("{MAC_LABEL}.plist"));
    run(Command::new("launchctl").arg("unload").arg(&plist));
    if !enable {
        let _ = std::fs::remove_file(&plist);
        return Ok(());
    }
    std::fs::create_dir_all(plist.parent().unwrap())?;
    std::fs::write(
        &plist,
        format!(
            "<?xml version=\"1.0\" encoding=\"UTF-8\"?>\n<!DOCTYPE plist PUBLIC \"-//Apple//DTD PLIST 1.0//EN\" \"http://www.apple.com/DTDs/PropertyList-1.0.dtd\">\n<plist version=\"1.0\"><dict>\n<key>Label</key><string>{MAC_LABEL}</string>\n<key>ProgramArguments</key><array><string>{}</string><string>daemon</string></array>\n<key>RunAtLoad</key><true/>\n<key>KeepAlive</key><true/>\n</dict></plist>\n",
            xml_escape(&exe.display().to_string())
        ),
    )?;
    if !run(Command::new("launchctl").arg("load").arg(&plist)) {
        return Err(anyhow!("launchctl could not load {}", plist.display()));
    }
    report.push(
        "Helper installed. It waits in the background and works only while the game runs.".into(),
    );
    Ok(())
}

#[cfg(windows)]
fn autostart(exe: &Path, enable: bool, report: &mut Vec<String>) -> Result<()> {
    const RUN_KEY: &str = "HKCU\\Software\\Microsoft\\Windows\\CurrentVersion\\Run";
    let dir = exe.parent().unwrap();
    let vbs = dir.join("start-hidden.vbs");
    // Stop a daemon that is already running.
    stop_windows_daemons();
    if !enable {
        run(Command::new("reg").args(["delete", RUN_KEY, "/v", "MistriaTogether", "/f"]));
        let _ = std::fs::remove_file(&vbs);
        return Ok(());
    }
    // Window style 0 = hidden: the companion never shows a console.
    // wscript reads the file in the system code page unless it is UTF-16 with
    // a BOM, which keeps paths such as C:\Users\Jörg working.
    let script = format!(
        "CreateObject(\"WScript.Shell\").Run \"\"\"{}\"\" daemon\", 0, False\r\n",
        exe.display()
    );
    let mut bytes = vec![0xFF, 0xFE];
    for unit in script.encode_utf16() {
        bytes.extend_from_slice(&unit.to_le_bytes());
    }
    std::fs::write(&vbs, bytes)?;
    let value = format!("wscript.exe \"{}\"", vbs.display());
    if !run(Command::new("reg").args([
        "add",
        RUN_KEY,
        "/v",
        "MistriaTogether",
        "/t",
        "REG_SZ",
        "/d",
        &value,
        "/f",
    ])) {
        return Err(anyhow!(
            "could not register the companion to start with Windows"
        ));
    }
    if !run(Command::new("wscript.exe").arg(&vbs)) {
        return Err(anyhow!("could not start the companion in the background"));
    }
    report.push(
        "Helper installed (no window). It waits in the background and works only while the game runs."
            .into(),
    );
    report.push("The first time you host, Windows Firewall will ask to allow it: say yes.".into());
    Ok(())
}

#[cfg(not(any(target_os = "linux", target_os = "macos", windows)))]
fn autostart(_exe: &Path, _enable: bool, _report: &mut Vec<String>) -> Result<()> {
    Err(anyhow!(
        "background start is not supported on this system; run `mistria-together daemon` yourself"
    ))
}

/// Install the background companion and place the mod. Returns lines to show.
const DATA_DIR_FILE: &str = "data-dir.txt";

/// Remember a `--data-dir` given to `install`, for the background companion
/// (which is started without arguments).
pub fn save_data_dir(dir: &Path) -> Result<()> {
    save_data_dir_in(&install_dir()?, dir)
}

fn save_data_dir_in(install: &Path, dir: &Path) -> Result<()> {
    std::fs::create_dir_all(install)?;
    // The background copy starts in another working directory.
    let dir = std::path::absolute(dir)?;
    std::fs::write(install.join(DATA_DIR_FILE), dir.display().to_string())?;
    Ok(())
}

/// The data directory saved by `install --data-dir`, if any.
pub fn saved_data_dir() -> Option<PathBuf> {
    let text = std::fs::read_to_string(install_dir().ok()?.join(DATA_DIR_FILE)).ok()?;
    let text = text.trim();
    (!text.is_empty()).then(|| PathBuf::from(text))
}

pub fn install() -> Result<Vec<String>> {
    let mut report = Vec::new();
    let dir = install_dir()?;
    if cfg!(windows) {
        // A running copy keeps its file locked on Windows.
        stop_windows_daemons();
        std::thread::sleep(std::time::Duration::from_millis(400));
    }
    let exe = copy_self(&dir)?;
    autostart(&exe, true, &mut report)?;
    place_mod(&mut report);
    report.push("In the game: choose Multiplayer on the title screen to host or join.".into());
    if let Some(line) = crate::play::launch_options() {
        report.push(format!("To get updates before the game starts: in Steam, right-click Fields of Mistria > Properties > Launch Options, and paste this line:\n\n    {line}\n"));
    }
    Ok(report)
}

/// Escape a path for the inside of a quoted `Exec=` / `ExecStart=` value:
/// backslash and double quote, plus `%` (a specifier in both formats).
#[cfg(target_os = "linux")]
fn exec_quote(path: &str, systemd: bool) -> String {
    let mut out = String::new();
    for c in path.chars() {
        match c {
            '\\' => out.push_str("\\\\"),
            '"' => out.push_str("\\\""),
            '%' => out.push_str("%%"),
            '$' if systemd => out.push_str("$$"),
            _ => out.push(c),
        }
    }
    out
}

#[cfg(target_os = "macos")]
fn xml_escape(text: &str) -> String {
    text.replace('&', "&amp;")
        .replace('<', "&lt;")
        .replace('>', "&gt;")
}

/// Remove `link.json` from every exchange folder of one game data folder:
/// `ipc` and each `--instance`'s `ipc_<name>`.
fn remove_status_files(data_dir: &Path) {
    let ipc = crate::paths::ipc_dir(data_dir, None);
    let Some(Ok(entries)) = ipc.parent().map(std::fs::read_dir) else {
        return;
    };
    for entry in entries.flatten() {
        let name = entry.file_name();
        let name = name.to_string_lossy();
        if name == "ipc" || name.starts_with("ipc_") {
            let _ = std::fs::remove_file(entry.path().join("link.json"));
        }
    }
}

pub fn uninstall() -> Result<Vec<String>> {
    let mut report = Vec::new();
    let dir = install_dir()?;
    autostart(&dir.join(exe_name()), false, &mut report)?;
    // A killed companion leaves its status file behind; the game would read it
    // as "the helper is running".
    for data in crate::paths::data_dir_candidates()
        .into_iter()
        .chain(saved_data_dir())
    {
        remove_status_files(&data);
    }
    match std::fs::remove_dir_all(&dir) {
        Ok(()) => report.push("Background companion removed. If its line is in the game's launch options in Steam, delete it there, or the game does not start.".into()),
        Err(e) => report.push(format!(
            "The background companion no longer starts at login, but its folder {} could not be deleted ({e}). Delete it by hand.",
            dir.display()
        )),
    }
    report.push(
        "To remove the mod too, delete the mt folder from your MOMI mods folder and run MOMI."
            .into(),
    );
    Ok(report)
}

#[cfg(test)]
mod tests {
    #[test]
    fn letters_outside_english_come_as_numbers() {
        assert_eq!(
            text_from_numbers("44-3A-2F-4A-C3-B6-72-67\r\n").as_deref(),
            Some("D:/Jörg")
        );
        assert_eq!(text_from_numbers(""), None);
        assert_eq!(text_from_numbers("no such thing"), None);
    }

    #[cfg(windows)]
    #[test]
    fn powershell_gives_letters_outside_english() {
        assert_eq!(
            powershell_text("('J' + [char]0xF6 + 'rg' + [char]0x4E2D)").as_deref(),
            Some("Jörg中")
        );
    }

    #[test]
    fn steam_folder_in_the_registry_answer() {
        let answer = "\r\nHKEY_CURRENT_USER\\Software\\Valve\\Steam\r\n    SteamPath    REG_SZ    d:/my games/steam\r\n\r\n";
        assert_eq!(
            super::steam_path_in(answer),
            Some(std::path::PathBuf::from("d:/my games/steam"))
        );
        assert_eq!(super::steam_path_in("ERROR: not found"), None);
    }

    #[test]
    fn daemon_argv_filter_skips_instances() {
        let v = |s: &str| s.split(' ').map(String::from).collect::<Vec<_>>();
        assert!(super::is_plain_daemon_argv(&v(
            "/x/mistria-together daemon"
        )));
        assert!(super::is_plain_daemon_argv(&v(
            "mistria-together --lan daemon"
        )));
        assert!(!super::is_plain_daemon_argv(&v(
            "mistria-together daemon --instance a"
        )));
        assert!(!super::is_plain_daemon_argv(&v(
            "mistria-together --instance a daemon"
        )));
        assert!(!super::is_plain_daemon_argv(&v(
            "mistria-together --instance=a daemon"
        )));
        assert!(!super::is_plain_daemon_argv(&v(
            "/x/mistria-together daemon --data-dir /rig/w1p1"
        )));
        assert!(!super::is_plain_daemon_argv(&v("mistria-together install")));
        assert!(!super::is_plain_daemon_argv(&v(
            "vim mistria-together daemon"
        )));
        assert!(!super::is_plain_daemon_argv(&[]));
    }

    use super::*;

    #[test]
    fn only_windows_daemons_are_stopped() {
        let list = concat!(
            "10 \"C:\\Users\\A B\\AppData\\Local\\MistriaTogether\\mistria-together.exe\" daemon\r\n",
            "11 mistria-together.exe relay --port 7777\r\n",
            "12 \"C:\\x\\mistria-together.exe\" daemon --instance two\r\n",
            "13 \"C:\\x daemon\\mistria-together.exe\" relay\r\n",
            "14 mistria-together.exe  daemon\r\n",
            "15 mistria-together.exe daemon\r\n",
            "16 \r\n",
        );
        assert_eq!(windows_daemon_pids(list, 15), [10, 14]);
    }

    #[cfg(target_os = "linux")]
    #[test]
    fn the_game_itself_starts_the_service() {
        let unit = super::path_unit(&["/a b/100%/ipc".into(), "/c/ipc".into()]);
        assert!(unit.contains("\nPathChanged=/a b/100%%/ipc/game.json\n"));
        assert!(unit.contains("\nPathChanged=/c/ipc/game.json\n"));
        assert!(unit.contains("\nUnit=mistria-together.service\n"));
    }

    #[cfg(target_os = "linux")]
    #[test]
    fn paths_are_escaped_for_service_files() {
        assert_eq!(exec_quote("/a b/c%d", true), "/a b/c%%d");
        assert_eq!(exec_quote("/a\"b$", true), "/a\\\"b$$");
        assert_eq!(exec_quote("/a$", false), "/a$");
    }

    #[cfg(target_os = "macos")]
    #[test]
    fn paths_are_escaped_for_plists() {
        assert_eq!(xml_escape("/a&b<c>"), "/a&amp;b&lt;c&gt;");
    }

    #[test]
    fn a_relative_data_dir_is_saved_as_absolute() {
        let install = tempfile::tempdir().unwrap();
        save_data_dir_in(install.path(), Path::new("rel")).unwrap();
        let saved = std::fs::read_to_string(install.path().join(DATA_DIR_FILE)).unwrap();
        assert!(Path::new(&saved).is_absolute(), "{saved}");
    }

    #[test]
    fn every_instances_status_file_is_removed() {
        let data = tempfile::tempdir().unwrap();
        let dirs = [None, Some("two")].map(|i| crate::paths::ipc_dir(data.path(), i));
        for dir in &dirs {
            std::fs::create_dir_all(dir).unwrap();
            std::fs::write(dir.join("link.json"), "{}").unwrap();
        }
        remove_status_files(data.path());
        for dir in &dirs {
            assert!(!dir.join("link.json").exists(), "{}", dir.display());
        }
    }

    fn mod_tree(root: &Path, name: &str, content: &str) -> PathBuf {
        let path = root.join(name);
        std::fs::create_dir_all(path.join("gml")).unwrap();
        std::fs::write(path.join("manifest.toml"), content).unwrap();
        std::fs::write(path.join("gml/main.gml"), "source").unwrap();
        path
    }

    #[test]
    fn installs_extracted_tree_and_replaces_own_version() {
        let temp = tempfile::tempdir().unwrap();
        let source = mod_tree(temp.path(), "bundle", MOD_MANIFEST_NAME);
        let mods = temp.path().join("mods");
        install_mod_dir(&source, &mods).unwrap();
        assert_eq!(
            std::fs::read_to_string(mods.join("mt/gml/main.gml")).unwrap(),
            "source"
        );
        std::fs::write(mods.join("mt/old.txt"), "old").unwrap();
        install_mod_dir(&source, &mods).unwrap();
        assert!(!mods.join("mt/old.txt").exists());
    }

    #[test]
    fn refuses_to_replace_unrelated_folder() {
        let temp = tempfile::tempdir().unwrap();
        let source = mod_tree(temp.path(), "bundle", MOD_MANIFEST_NAME);
        let mods = temp.path().join("mods");
        mod_tree(&mods, "mt", "name = \"Another Mod\"");
        assert!(install_mod_dir(&source, &mods).is_err());
        assert_eq!(
            std::fs::read_to_string(mods.join("mt/manifest.toml")).unwrap(),
            "name = \"Another Mod\""
        );
    }

    #[test]
    fn invalid_source_does_not_remove_existing_install() {
        let temp = tempfile::tempdir().unwrap();
        let mods = temp.path().join("mods");
        let old = mod_tree(&mods, "mt", MOD_MANIFEST_NAME);
        std::fs::write(old.join("gml/main.gml"), "previous").unwrap();
        let bad_source = temp.path().join("bad");
        std::fs::create_dir_all(&bad_source).unwrap();
        assert!(install_mod_dir(&bad_source, &mods).is_err());
        assert_eq!(
            std::fs::read_to_string(mods.join("mt/gml/main.gml")).unwrap(),
            "previous"
        );
    }
}
