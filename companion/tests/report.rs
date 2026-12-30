// SPDX-License-Identifier: GPL-3.0-or-later
//! The bug report as `mistria-together logs` writes it, under a made-up home.

use std::io::Read;

/// Every file in the ZIP as (name, text).
fn unzip(zip: &[u8]) -> Vec<(String, String)> {
    let number = |at: usize, len: usize| {
        zip[at..at + len]
            .iter()
            .rev()
            .fold(0usize, |n, b| n * 256 + *b as usize)
    };
    let mut at = 0;
    let mut files = Vec::new();
    while zip[at..].starts_with(b"PK\x03\x04") {
        let (packed, name_len) = (number(at + 18, 4), number(at + 26, 2));
        let body = at + 30 + name_len;
        let name = String::from_utf8_lossy(&zip[at + 30..body]).into_owned();
        let mut text = String::new();
        flate2::read::DeflateDecoder::new(&zip[body..body + packed])
            .read_to_string(&mut text)
            .unwrap();
        files.push((name, text));
        at = body + packed;
    }
    files
}

#[test]
fn no_file_in_the_report_names_the_home_folder() {
    let root = tempfile::tempdir().unwrap();
    let home = root.path().join("annexample");
    let data = home.join("FieldsOfMistria");
    let ours = data.join("mod_data/mistria_together");
    // Where each system keeps the companion and its log.
    let installed = home.join(if cfg!(windows) {
        "MistriaTogether"
    } else if cfg!(target_os = "macos") {
        "Library/Application Support/MistriaTogether"
    } else {
        ".local/share/mistria-together"
    });
    let out = root.path().join("out");
    for dir in [&ours.join("logs"), &ours.join("ipc"), &installed] {
        std::fs::create_dir_all(dir).unwrap();
    }
    let plain = home.display().to_string();
    let line = format!(
        "ready, ipc dir {plain}/x and {} and {}\n",
        plain.replace('/', "\\"),
        plain.replace('/', "\\\\")
    );
    std::fs::write(ours.join("logs/mod.log"), &line).unwrap();
    std::fs::write(installed.join("companion.log"), &line).unwrap();
    let json = serde_json::json!({ "dir": plain, "steam": { "join": "steam:123456",
        "friends": [{ "name": "annexample", "addr": "steam:123456" }] } })
    .to_string();
    std::fs::write(ours.join("mistria_together.json"), &json).unwrap();
    std::fs::write(ours.join("ipc/game.json"), &json).unwrap();

    let run = std::process::Command::new(env!("CARGO_BIN_EXE_mistria-together"))
        .arg("logs")
        .arg("--data-dir")
        .arg(&data)
        .env("HOME", &home)
        .env("USERPROFILE", &home)
        .env("LOCALAPPDATA", &home)
        .env_remove("XDG_DATA_HOME")
        .env("MISTRIA_TOGETHER_REPORT_DIR", &out)
        .stdin(std::process::Stdio::null())
        .output()
        .unwrap();
    assert!(run.status.success());
    let zip = std::fs::read_dir(&out).unwrap().next().unwrap().unwrap();
    let files = unzip(&std::fs::read(zip.path()).unwrap());
    assert!(files.len() >= 5, "{files:?}");
    for (name, text) in files {
        assert!(!text.contains("annexample"), "{name}: {text}");
        assert!(!text.contains("123456"), "{name}: {text}");
    }
}
