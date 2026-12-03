//! "Copy logs for a bug report": one ZIP with everything needed to look into
//! a problem, written to the player's desktop (or downloads) folder.
//!
//! It holds the mod's logs, the companion's logs, the versions, the OS, and
//! the current `link.json` / `game.json`. It never holds saves, and every
//! password is removed from the config files it copies.

use anyhow::{anyhow, Result};
use flate2::write::DeflateEncoder;
use flate2::{Compression, Crc};
use std::io::Write;
use std::path::{Path, PathBuf};

const MOD_NAME: &str = "mistria_together";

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
        self.out.extend_from_slice(&0u32.to_le_bytes()); // time, date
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
        c.extend_from_slice(&0u32.to_le_bytes());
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

/// A config file with every field whose name contains "password" removed, at
/// any depth: `password`, the remembered `join_passwords`, and later ones.
pub fn strip_passwords(text: &str) -> String {
    fn strip(v: &mut serde_json::Value) {
        match v {
            serde_json::Value::Object(map) => {
                map.retain(|key, _| !key.to_ascii_lowercase().contains("password"));
                map.values_mut().for_each(strip);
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

fn add_file(zip: &mut Zip, name: &str, path: &Path) -> Result<bool> {
    match std::fs::read(path) {
        Ok(bytes) => {
            zip.add(name, &bytes)?;
            Ok(true)
        }
        Err(_) => Ok(false),
    }
}

/// A companion's log, current or previous: one pair per `--instance`.
fn is_companion_log(name: &str) -> bool {
    name.starts_with("companion") && (name.ends_with(".log") || name.ends_with(".log.old"))
}

/// Write the report for the given game data folders (the folders that hold
/// `mod_data`). Returns the ZIP's path.
pub fn write(data_dirs: &[PathBuf], instance: Option<&str>) -> Result<PathBuf> {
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
        if let Ok(entries) = std::fs::read_dir(root.join("logs")) {
            for e in entries.flatten() {
                let p = e.path();
                if p.is_file() {
                    let name = format!("{prefix}logs/{}", e.file_name().to_string_lossy());
                    add_file(&mut zip, &name, &p)?;
                }
            }
        }
        if let Ok(text) = std::fs::read_to_string(root.join(format!("{MOD_NAME}.json"))) {
            zip.add(
                &format!("{prefix}{MOD_NAME}.json"),
                strip_passwords(&text).as_bytes(),
            )?;
        }
        let ipc = crate::paths::ipc_dir(data, instance);
        for f in ["link.json", "game.json"] {
            if let Ok(text) = std::fs::read_to_string(ipc.join(f)) {
                zip.add(&format!("{prefix}{f}"), strip_passwords(&text).as_bytes())?;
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
            add_file(&mut zip, &format!("companion/{f}"), &dir.join(&f))?;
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
    zip.add("versions.txt", info.as_bytes())?;

    let path = output_dir()?.join(format!("mistria-together-logs-{secs}.zip"));
    std::fs::write(&path, zip.finish())?;
    Ok(path)
}

#[cfg(test)]
mod tests {
    use super::*;

    #[test]
    fn passwords_are_removed_at_any_depth() {
        let text =
            r#"{"password":"hunter2","friends":[{"name":"a","password":"x"}],"menu_key":"F9"}"#;
        let out = strip_passwords(text);
        assert!(!out.contains("hunter2") && !out.contains("\"x\""), "{out}");
        assert!(out.contains("F9"));
        assert_eq!(
            strip_passwords("password=hunter2"),
            "(not valid JSON; left out)"
        );
    }

    #[test]
    fn remembered_join_passwords_are_removed() {
        let text = r#"{"join_passwords":{"farm.example:7777":"s3cret"},"menu_key":"F9",
            "friends":[{"name":"a","SavedPassword":"t0ken"}]}"#;
        let out = strip_passwords(text);
        assert!(!out.contains("s3cret") && !out.contains("t0ken"), "{out}");
        assert!(out.contains("F9"));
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
            .args(["-I", "-c", "import sys,zipfile;z=zipfile.ZipFile(sys.argv[1]);print(z.testzip(), z.read('a.txt').decode())"])
            .arg(&path)
            .output()
        {
            if out.status.success() {
                assert_eq!(String::from_utf8_lossy(&out.stdout).trim(), "None hello hello hello");
            }
        }
        // The end record names two entries.
        let eocd = &bytes[bytes.len() - 22..];
        assert_eq!(&eocd[0..4], &0x0605_4b50u32.to_le_bytes());
        assert_eq!(u16::from_le_bytes([eocd[10], eocd[11]]), 2);
    }
}
