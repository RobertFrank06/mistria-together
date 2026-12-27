//! Finding the game's save-data directory, which is where the mod and the
//! companion exchange files.

use std::path::{Path, PathBuf};

pub const MOD_NAME: &str = "mistria_together";
const GAME_DIR: &str = "FieldsOfMistria";
const STEAM_APP_ID: &str = "2142790";

fn env_path(name: &str) -> Option<PathBuf> {
    std::env::var_os(name)
        .filter(|v| !v.is_empty())
        .map(PathBuf::from)
}

/// Every place the game might keep its data on this machine, most likely
/// first. Not all of them exist.
pub fn data_dir_candidates() -> Vec<PathBuf> {
    let mut roots: Vec<PathBuf> = Vec::new();
    let home = env_path("HOME").or_else(|| env_path("USERPROFILE"));

    if cfg!(windows) {
        if let Some(local) = env_path("LOCALAPPDATA") {
            roots.push(local.join(GAME_DIR));
        }
    } else if cfg!(target_os = "macos") {
        if let Some(home) = &home {
            roots.push(home.join("Library/Application Support").join(GAME_DIR));
        }
    } else {
        // Native Linux build.
        if let Some(xdg) = env_path("XDG_DATA_HOME") {
            roots.push(xdg.join(GAME_DIR));
        }
        if let Some(home) = &home {
            roots.push(home.join(".local/share").join(GAME_DIR));
            // Native build under Flatpak or Snap Steam (their own data folders).
            roots.push(
                home.join(".var/app/com.valvesoftware.Steam/data")
                    .join(GAME_DIR),
            );
            roots.push(
                home.join(".var/app/com.valvesoftware.Steam/.local/share")
                    .join(GAME_DIR),
            );
            roots.push(home.join("snap/steam/common/.local/share").join(GAME_DIR));
            // Windows build under Proton, in every Steam library folder.
            let mut libraries: Vec<PathBuf> = Vec::new();
            for steam in [
                ".local/share/Steam",
                ".steam/steam",
                ".var/app/com.valvesoftware.Steam/.local/share/Steam",
                "snap/steam/common/.local/share/Steam",
            ] {
                let steam = home.join(steam);
                libraries.push(steam.clone());
                if let Ok(text) =
                    std::fs::read_to_string(steam.join("steamapps/libraryfolders.vdf"))
                {
                    libraries.extend(library_paths(&text));
                }
            }
            for lib in libraries {
                roots.push(
                    lib.join("steamapps/compatdata")
                        .join(STEAM_APP_ID)
                        .join("pfx/drive_c/users/steamuser/AppData/Local")
                        .join(GAME_DIR),
                );
            }
        }
    }

    // Beta branches keep their data one level down (FieldsOfMistria/beta/...).
    let mut out = Vec::new();
    for root in roots {
        if out.contains(&root) {
            continue;
        }
        if let Ok(entries) = std::fs::read_dir(&root) {
            for entry in entries.flatten() {
                let path = entry.path();
                if path.is_dir() && path.join("saves").is_dir() {
                    out.push(path);
                }
            }
        }
        out.push(root);
    }
    out
}

/// The `"path"` entries of Steam's `libraryfolders.vdf` (other library folders).
pub(crate) fn library_paths(vdf: &str) -> Vec<PathBuf> {
    vdf.lines()
        .filter_map(|line| {
            let mut parts = line.split('"').filter(|p| !p.trim().is_empty());
            (parts.next()? == "path")
                .then(|| parts.next().map(|p| PathBuf::from(p.replace("\\\\", "/"))))?
        })
        .collect()
}

/// The ipc directory inside a game data directory.
pub fn ipc_dir(data_dir: &Path, instance: Option<&str>) -> PathBuf {
    let name = match instance {
        Some(i) if !i.is_empty() => format!("ipc_{i}"),
        _ => "ipc".to_string(),
    };
    data_dir.join("mod_data").join(MOD_NAME).join(name)
}

/// The ipc directories to watch: the explicit one, or all candidates.
pub fn ipc_dirs(explicit: Option<&Path>, instance: Option<&str>) -> Vec<PathBuf> {
    match explicit {
        Some(dir) => vec![ipc_dir(dir, instance)],
        None => without_aliases(
            data_dir_candidates()
                .iter()
                .map(|d| ipc_dir(d, instance))
                .collect(),
        ),
    }
}

/// One entry for each real folder: `~/.steam/steam` is usually a link to
/// `~/.local/share/Steam`, and locking the same folder twice fails.
fn without_aliases(dirs: Vec<PathBuf>) -> Vec<PathBuf> {
    let mut seen: Vec<PathBuf> = Vec::new();
    dirs.into_iter()
        .filter(|dir| {
            // The nearest existing parent decides: the folder itself may come later.
            let real = dir
                .ancestors()
                .find_map(|a| {
                    let real = std::fs::canonicalize(a).ok()?;
                    Some(real.join(dir.strip_prefix(a).ok()?))
                })
                .unwrap_or_else(|| dir.clone());
            let new = !seen.contains(&real);
            if new {
                seen.push(real);
            }
            new
        })
        .collect()
}

#[cfg(test)]
mod tests {
    use super::{library_paths, without_aliases};
    use std::path::PathBuf;

    #[cfg(unix)]
    #[test]
    fn a_linked_steam_folder_counts_once() {
        let root = std::env::temp_dir().join(format!("mt-alias-{}", std::process::id()));
        let _ = std::fs::remove_dir_all(&root);
        std::fs::create_dir_all(root.join("real")).unwrap();
        std::os::unix::fs::symlink(root.join("real"), root.join("link")).unwrap();
        // Before and after the game made its folder.
        for _ in 0..2 {
            let dirs = vec![root.join("real/ipc"), root.join("link/ipc")];
            assert_eq!(without_aliases(dirs), vec![root.join("real/ipc")]);
            std::fs::create_dir_all(root.join("real/ipc")).unwrap();
        }
        let _ = std::fs::remove_dir_all(&root);
    }

    #[test]
    fn steam_library_folders_are_read() {
        let vdf = "\"libraryfolders\"\n{\n\t\"0\"\n\t{\n\t\t\"path\"\t\t\"/home/u/.local/share/Steam\"\n\t}\n\t\"1\"\n\t{\n\t\t\"path\"\t\t\"/mnt/games/SteamLibrary\"\n\t}\n}\n";
        assert_eq!(
            library_paths(vdf),
            vec![
                PathBuf::from("/home/u/.local/share/Steam"),
                PathBuf::from("/mnt/games/SteamLibrary")
            ]
        );
    }
}
