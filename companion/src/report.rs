//! "Copy logs for a bug report": one ZIP with everything needed to look into
//! a problem, written to the player's desktop (or downloads) folder.
//!
//! It holds the mod's logs, the companion's logs, the versions, the OS, and
//! the current `link.json` / `game.json`. It never holds saves, and every
//! password is removed from the config files it copies. Addresses in those
//! files are masked (the report is usually attached to a public issue); the
//! logs still name them.

use anyhow::{anyhow, Result};
use flate2::write::DeflateEncoder;
use flate2::{Compression, Crc};
use std::io::Write;
use std::path::{Path, PathBuf};

const MOD_NAME: &str = "mistria_together";

/// Midnight, 1 January 1980, the earliest date a ZIP can hold. All zeros is
/// month 0, day 0, which some unpackers complain about.
const DOS_TIME_DATE: u32 = 0x0021 << 16;

/// A minimal ZIP writer (deflate, no ZIP64): enough for a few log files.
struct Zip {
    out: Vec<u8>,
    central: Vec<u8>,
    count: u16,
}

impl Zip {
    fn new() -> Self {
        Zip {
            out: Vec::new(),
            central: Vec::new(),
            count: 0,
        }
    }

    fn add(&mut self, name: &str, data: &[u8]) -> Result<()> {
        let mut crc = Crc::new();
        crc.update(data);
        let mut enc = DeflateEncoder::new(Vec::new(), Compression::default());
        enc.write_all(data)?;
        let packed = enc.finish()?;
        let (size, packed_len) = (data.len() as u32, packed.len() as u32);
        let offset = self.out.len() as u32;
        let name_b = name.as_bytes();
        // Local file header.
        self.out.extend_from_slice(&0x0403_4b50u32.to_le_bytes());
        self.out.extend_from_slice(&20u16.to_le_bytes()); // version needed
        self.out.extend_from_slice(&0x0800u16.to_le_bytes()); // UTF-8 names
        self.out.extend_from_slice(&8u16.to_le_bytes()); // deflate
        self.out.extend_from_slice(&DOS_TIME_DATE.to_le_bytes());
        self.out.extend_from_slice(&crc.sum().to_le_bytes());
        self.out.extend_from_slice(&packed_len.to_le_bytes());
        self.out.extend_from_slice(&size.to_le_bytes());
        self.out
            .extend_from_slice(&(name_b.len() as u16).to_le_bytes());
        self.out.extend_from_slice(&0u16.to_le_bytes());
        self.out.extend_from_slice(name_b);
        self.out.extend_from_slice(&packed);
        // Central directory entry.
        let c = &mut self.central;
        c.extend_from_slice(&0x0201_4b50u32.to_le_bytes());
        c.extend_from_slice(&20u16.to_le_bytes()); // made by
        c.extend_from_slice(&20u16.to_le_bytes()); // needed
        c.extend_from_slice(&0x0800u16.to_le_bytes());
        c.extend_from_slice(&8u16.to_le_bytes());
        c.extend_from_slice(&DOS_TIME_DATE.to_le_bytes());
        c.extend_from_slice(&crc.sum().to_le_bytes());
        c.extend_from_slice(&packed_len.to_le_bytes());
        c.extend_from_slice(&size.to_le_bytes());
        c.extend_from_slice(&(name_b.len() as u16).to_le_bytes());
        c.extend_from_slice(&[0u8; 8]); // extra, comment, disk, internal attrs
        c.extend_from_slice(&0u32.to_le_bytes()); // external attrs
        c.extend_from_slice(&offset.to_le_bytes());
        c.extend_from_slice(name_b);
        self.count += 1;
        Ok(())
    }

    fn finish(mut self) -> Vec<u8> {
        let cd_offset = self.out.len() as u32;
        let cd_len = self.central.len() as u32;
        self.out.extend_from_slice(&self.central);
        self.out.extend_from_slice(&0x0605_4b50u32.to_le_bytes());
        self.out.extend_from_slice(&[0u8; 4]); // disk numbers
        self.out.extend_from_slice(&self.count.to_le_bytes());
        self.out.extend_from_slice(&self.count.to_le_bytes());
        self.out.extend_from_slice(&cd_len.to_le_bytes());
        self.out.extend_from_slice(&cd_offset.to_le_bytes());
        self.out.extend_from_slice(&0u16.to_le_bytes());
        self.out
    }
}

/// Fields that hold an address (of a friend, a relay, a heard host or this machine) or
/// Steam friends.
const ADDRESS_KEYS: [&str; 10] = [
    "addr",
    "address",
    "detail",
    "friends",
    "hosts",
    "info_addr",
    "info_error",
    "join",
    "last_address",
    "relay",
];

/// Replace every non-empty string in `v`, keeping how many there were.
fn mask(v: &mut serde_json::Value) {
    match v {
        serde_json::Value::String(s) if !s.is_empty() => *s = "(address)".into(),
        serde_json::Value::Array(items) => items.iter_mut().for_each(mask),
        serde_json::Value::Object(map) => map.values_mut().for_each(mask),
        _ => {}
    }
}

/// A config file made fit to publish, at any depth: every field whose name
/// contains "password" is removed (`password`, the remembered
/// `join_passwords`, and later ones) and addresses are masked.
pub fn sanitize(text: &str) -> String {
    fn strip(v: &mut serde_json::Value) {
        match v {
            serde_json::Value::Object(map) => {
                map.retain(|key, _| !key.to_ascii_lowercase().contains("password"));
                for (key, value) in map.iter_mut() {
                    if ADDRESS_KEYS.contains(&key.as_str()) {
                        mask(value);
                    } else {
                        strip(value);
                    }
                }
            }
            serde_json::Value::Array(items) => items.iter_mut().for_each(strip),
            _ => {}
        }
    }
    match serde_json::from_str::<serde_json::Value>(text) {
        Ok(mut v) => {
            strip(&mut v);
            serde_json::to_string_pretty(&v).unwrap_or_default()
        }
        // Not JSON: never copy it, it might hold the password in another form.
        Err(_) => "(not valid JSON; left out)".into(),
    }
}

/// Where the report goes: the desktop, else downloads, else the home folder
/// (`MISTRIA_TOGETHER_REPORT_DIR` overrides it).
fn output_dir() -> Result<PathBuf> {
    // The test rig keeps reports out of the real desktop.
    if let Some(dir) = std::env::var_os("MISTRIA_TOGETHER_REPORT_DIR").filter(|d| !d.is_empty()) {
        let dir = PathBuf::from(dir);
        std::fs::create_dir_all(&dir)?;
        return Ok(dir);
    }
    let home = std::env::var_os("HOME")
        .or_else(|| std::env::var_os("USERPROFILE"))
        .map(PathBuf::from)
        .ok_or_else(|| anyhow!("cannot find your home folder"))?;
    for sub in ["Desktop", "Downloads"] {
        let d = home.join(sub);
        if d.is_dir() {
            return Ok(d);
        }
    }
    Ok(home)
}

fn add_file(zip: &mut Zip, name: &str, path: &Path, homes: &[String]) -> Result<()> {
    if let Ok(bytes) = std::fs::read(path) {
        add_text(zip, name, &String::from_utf8_lossy(&bytes), homes)?;
    }
    Ok(())
}

/// A companion's log, current or previous: one pair per `--instance`.
fn is_companion_log(name: &str) -> bool {
    name.starts_with("companion") && (name.ends_with(".log") || name.ends_with(".log.old"))
}

/// The text with every spelling of a home folder written as `~`: it often
/// carries the user's name (X15). Both slash forms, also JSON-escaped, and
/// any case with `no_case` (Windows).
fn redact_home(text: &str, homes: &[String], no_case: bool) -> String {
    let mut needles = Vec::new();
    for home in homes {
        let home = home.trim_end_matches(['/', '\\']);
        if home.len() < 2 {
            continue;
        }
        let back = home.replace('/', "\\");
        needles.push(back.replace('\\', "\\\\"));
        needles.push(home.replace('\\', "/"));
        needles.push(back);
    }
    let same = |a: char, b: char| a == b || (no_case && a.to_lowercase().eq(b.to_lowercase()));
    // The length of `needle` at the start of `rest`, if it is a whole folder
    // name there (`/home/ann` is not in `/home/annette`).
    let matches = |rest: &str, needle: &str| {
        let mut chars = rest.chars();
        let mut len = 0;
        for n in needle.chars() {
            let c = chars.next().filter(|&c| same(c, n))?;
            len += c.len_utf8();
        }
        let longer = chars
            .next()
            .is_some_and(|c| c.is_alphanumeric() || c == '_' || c == '-');
        (!longer).then_some(len)
    };
    let mut out = String::with_capacity(text.len());
    let mut rest = text;
    while let Some(c) = rest.chars().next() {
        if let Some(len) = needles.iter().find_map(|n| matches(rest, n)) {
            out.push('~');
            rest = &rest[len..];
        } else {
            out.push(c);
            rest = &rest[c.len_utf8()..];
        }
    }
    out
}

/// Add one text file to the report, without the home folder in it.
fn add_text(zip: &mut Zip, name: &str, text: &str, homes: &[String]) -> Result<()> {
    zip.add(name, redact_home(text, homes, cfg!(windows)).as_bytes())
}

/// Write the report for the given game data folders (the folders that hold
/// `mod_data`). Returns the ZIP's path.
pub fn write(data_dirs: &[PathBuf], instance: Option<&str>) -> Result<PathBuf> {
    write_to(&output_dir()?, data_dirs, instance)
}

/// How many games' reports are kept.
const KEPT: usize = 10;

/// The game starts its log anew each time. Keep the last one, with ours, in
/// `logs` beside this program, without anyone having to ask for it.
pub fn keep_last_game(data_dirs: &[PathBuf]) {
    let Ok(dir) = crate::install::install_dir().map(|d| d.join("logs")) else {
        return;
    };
    let changed = |p: &Path| std::fs::metadata(p).and_then(|m| m.modified()).ok();
    let mut kept: Vec<PathBuf> = std::fs::read_dir(&dir)
        .into_iter()
        .flatten()
        .flatten()
        .map(|e| e.path())
        .filter(|p| p.extension().is_some_and(|x| x == "zip"))
        .collect();
    kept.sort(); // named by the time they were written
    let played = data_dirs
        .iter()
        .filter_map(|d| changed(&d.join(GAME_LOG)))
        .max();
    let Some(played) = played else { return };
    if kept
        .last()
        .and_then(|p| changed(p))
        .is_some_and(|t| t >= played)
    {
        return;
    }
    let written = std::fs::create_dir_all(&dir)
        .map_err(Into::into)
        .and_then(|()| write_to(&dir, data_dirs, None));
    match written {
        Ok(path) => {
            crate::log!("the last game's logs are kept in {}", path.display());
            let old = (kept.len() + 1).saturating_sub(KEPT);
            for path in &kept[..old] {
                let _ = std::fs::remove_file(path);
            }
        }
        Err(e) => crate::log!("could not keep the last game's logs: {e:#}"),
    }
}

/// The game's own log, in its data folder: every mod's lines, and a crash.
const GAME_LOG: &str = "log.txt";

fn write_to(out: &Path, data_dirs: &[PathBuf], instance: Option<&str>) -> Result<PathBuf> {
    let homes: Vec<String> = ["HOME", "USERPROFILE"]
        .iter()
        .filter_map(|v| std::env::var(v).ok())
        .collect();
    let mut zip = Zip::new();
    let mut found = Vec::new();
    let secs = std::time::SystemTime::now()
        .duration_since(std::time::UNIX_EPOCH)
        .map(|d| d.as_secs())
        .unwrap_or(0);

    for (i, data) in data_dirs.iter().enumerate() {
        let root = data.join("mod_data").join(MOD_NAME);
        if !root.is_dir() {
            continue;
        }
        let prefix = if data_dirs.len() > 1 {
            format!("game{}/", i + 1)
        } else {
            "game/".into()
        };
        found.push(data.display().to_string());
        add_file(
            &mut zip,
            &format!("{prefix}{GAME_LOG}"),
            &data.join(GAME_LOG),
            &homes,
        )?;
        if let Ok(entries) = std::fs::read_dir(root.join("logs")) {
            for e in entries.flatten() {
                let p = e.path();
                if p.is_file() {
                    let name = format!("{prefix}logs/{}", e.file_name().to_string_lossy());
                    add_file(&mut zip, &name, &p, &homes)?;
                }
            }
        }
        if let Ok(text) = std::fs::read_to_string(root.join(format!("{MOD_NAME}.json"))) {
            let name = format!("{prefix}{MOD_NAME}.json");
            add_text(&mut zip, &name, &sanitize(&text), &homes)?;
        }
        let ipc = crate::paths::ipc_dir(data, instance);
        for f in ["link.json", "game.json"] {
            if let Ok(text) = std::fs::read_to_string(ipc.join(f)) {
                add_text(&mut zip, &format!("{prefix}{f}"), &sanitize(&text), &homes)?;
            }
        }
    }
    if let Ok(dir) = crate::install::install_dir() {
        let mut logs: Vec<String> = std::fs::read_dir(&dir)
            .into_iter()
            .flatten()
            .flatten()
            .map(|e| e.file_name().to_string_lossy().into_owned())
            .filter(|n| is_companion_log(n))
            .collect();
        logs.sort();
        for f in logs {
            add_file(&mut zip, &format!("companion/{f}"), &dir.join(&f), &homes)?;
        }
    }
    let info = format!(
        "Mistria Together bug report\n\
         companion version: {}\n\
         wire version: {}\n\
         os: {} ({})\n\
         written (unix seconds): {secs}\n\
         game data folders: {}\n\
         The mod's version and MT_PROTO are in game.json (ver, proto).\n",
        env!("CARGO_PKG_VERSION"),
        crate::proto::WIRE_VERSION,
        std::env::consts::OS,
        std::env::consts::ARCH,
        if found.is_empty() {
            "none found".to_string()
        } else {
            found.join(", ")
        },
    );
    add_text(&mut zip, "versions.txt", &info, &homes)?;

    let path = out.join(format!("mistria-together-logs-{secs}.zip"));
    std::fs::write(&path, zip.finish())?;
    Ok(path)
}

#[cfg(test)]
mod tests {
    use super::*;

    #[test]
    fn the_home_folder_is_not_named() {
        let unix = ["/home/ann".to_string()];
        assert_eq!(
            redact_home("in /home/ann/x, /home/annette, /home/ann", &unix, false),
            "in ~/x, /home/annette, ~"
        );
        assert_eq!(redact_home("/home/Ann/x", &unix, false), "/home/Ann/x");
        let windows = ["C:\\Users\\Jörg".to_string()];
        assert_eq!(
            redact_home(
                r"c:\users\JÖRG\a C:/Users/Jörg/b C:\\Users\\Jörg\\c",
                &windows,
                true
            ),
            r"~\a ~/b ~\\c"
        );
        assert_eq!(redact_home("/srv/x", &["/".to_string()], false), "/srv/x");
    }

    #[test]
    fn passwords_are_removed_at_any_depth() {
        let text =
            r#"{"password":"hunter2","friends":[{"name":"a","password":"x"}],"menu_key":"F9"}"#;
        let out = sanitize(text);
        assert!(!out.contains("hunter2") && !out.contains("\"x\""), "{out}");
        assert!(out.contains("F9"));
        assert_eq!(sanitize("password=hunter2"), "(not valid JSON; left out)");
    }

    #[test]
    fn remembered_join_passwords_are_removed() {
        let text = r#"{"join_passwords":{"farm.example:7777":"s3cret"},"menu_key":"F9",
            "friends":[{"name":"a","SavedPassword":"t0ken"}]}"#;
        let out = sanitize(text);
        assert!(!out.contains("s3cret") && !out.contains("t0ken"), "{out}");
        assert!(out.contains("F9"));
    }

    #[test]
    fn addresses_are_masked() {
        let text = r#"{"friends":[{"name":"Mia","address":"friend.example:7777"}],
            "last_address":"10.1.2.3","relay":"relay.example","addr":"10.9.9.9",
            "hosts":["100.64.0.7 (Tailscale)","192.168.1.4 (same network)"],
            "lan":[{"name":"Sam","addr":"192.168.1.9"}],"info_addr":"farm.example"}"#;
        let out = sanitize(text);
        for secret in ["Mia", "example", "10.", "100.64", "192.168"] {
            assert!(!out.contains(secret), "{secret} in {out}");
        }
        let v: serde_json::Value = serde_json::from_str(&out).unwrap();
        assert_eq!(v["friends"].as_array().unwrap().len(), 1);
        assert_eq!(v["hosts"].as_array().unwrap().len(), 2);
    }

    #[test]
    fn every_instances_log_is_reported() {
        for yes in [
            "companion.log",
            "companion.log.old",
            "companion_two.log",
            "companion_two.log.old",
        ] {
            assert!(is_companion_log(yes), "{yes}");
        }
        for no in ["companion.log.lock", "mistria-together", "data-dir.txt"] {
            assert!(!is_companion_log(no), "{no}");
        }
    }

    #[test]
    fn zip_is_readable() {
        let mut z = Zip::new();
        z.add("a.txt", b"hello hello hello").unwrap();
        z.add("dir/b.txt", b"").unwrap();
        let bytes = z.finish();
        let tmp = tempfile::tempdir().unwrap();
        let path = tmp.path().join("t.zip");
        std::fs::write(&path, &bytes).unwrap();
        // Python's zipfile is the independent reader, where available.
        if let Ok(out) = std::process::Command::new("python3")
            .args(["-I", "-c", "import sys,zipfile;z=zipfile.ZipFile(sys.argv[1]);print(z.testzip(), z.read('a.txt').decode(), z.getinfo('a.txt').date_time[:3])"])
            .arg(&path)
            .output()
        {
            if out.status.success() {
                assert_eq!(String::from_utf8_lossy(&out.stdout).trim(), "None hello hello hello (1980, 1, 1)");
            }
        }
        // The end record names two entries.
        let eocd = &bytes[bytes.len() - 22..];
        assert_eq!(&eocd[0..4], &0x0605_4b50u32.to_le_bytes());
        assert_eq!(u16::from_le_bytes([eocd[10], eocd[11]]), 2);
    }
}
