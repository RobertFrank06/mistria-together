//! Is the game itself running? Its heartbeat takes 15 s to be missed, and Steam
//! refuses to start the game again for as long as our worker holds it open.

/// The game's process name: 15 letters, all that Linux keeps of a name, so the
/// Windows version under Proton is found too.
#[cfg(any(target_os = "linux", windows))]
const GAME: &str = "FieldsOfMistria";

/// None: this system is not asked, only the heartbeat counts.
#[cfg(target_os = "linux")]
pub fn game_runs() -> Option<bool> {
    // The tests bring a game of their own.
    let game = std::env::var("MISTRIA_TOGETHER_GAME_PROCESS").unwrap_or_else(|_| GAME.into());
    let is_it = |process: &std::path::Path| {
        let stat = std::fs::read_to_string(process.join("stat")).unwrap_or_default();
        // "<pid> (<name>) <state> ...": Z has ended and waits for its parent.
        stat.split_once('(')
            .and_then(|(_, rest)| rest.rsplit_once(") "))
            .is_some_and(|(name, rest)| name == game && !rest.starts_with('Z'))
    };
    // Asked several times a second: only the first time looks at every process.
    static LAST: std::sync::Mutex<Option<std::path::PathBuf>> = std::sync::Mutex::new(None);
    let mut last = LAST.lock().unwrap();
    if last.as_deref().is_some_and(is_it) {
        return Some(true);
    }
    let dir = std::fs::read_dir("/proc").ok()?;
    *last = dir.flatten().map(|e| e.path()).find(|p| is_it(p));
    Some(last.is_some())
}

#[cfg(windows)]
pub fn game_runs() -> Option<bool> {
    use std::ffi::c_void;

    /// `PROCESSENTRY32W`.
    #[repr(C)]
    struct Entry {
        size: u32,
        usage: u32,
        pid: u32,
        heap: usize,
        module: u32,
        threads: u32,
        parent: u32,
        priority: i32,
        flags: u32,
        name: [u16; 260],
    }
    #[link(name = "kernel32")]
    extern "system" {
        fn CreateToolhelp32Snapshot(flags: u32, pid: u32) -> *mut c_void;
        fn Process32FirstW(snapshot: *mut c_void, entry: *mut Entry) -> i32;
        fn Process32NextW(snapshot: *mut c_void, entry: *mut Entry) -> i32;
        fn CloseHandle(handle: *mut c_void) -> i32;
    }
    const PROCESSES: u32 = 2;

    let mut entry: Entry = unsafe { std::mem::zeroed() };
    entry.size = std::mem::size_of::<Entry>() as u32;
    let snapshot = unsafe { CreateToolhelp32Snapshot(PROCESSES, 0) };
    if snapshot.is_null() || snapshot as isize == -1 {
        return None;
    }
    let mut found = false;
    let mut more = unsafe { Process32FirstW(snapshot, &mut entry) } != 0;
    while more && !found {
        let end = entry.name.iter().position(|c| *c == 0).unwrap_or(260);
        let name = String::from_utf16_lossy(&entry.name[..end]);
        found = name.eq_ignore_ascii_case(&format!("{GAME}.exe"));
        more = unsafe { Process32NextW(snapshot, &mut entry) } != 0;
    }
    unsafe { CloseHandle(snapshot) };
    Some(found)
}

#[cfg(not(any(target_os = "linux", windows)))]
pub fn game_runs() -> Option<bool> {
    None
}

#[cfg(test)]
mod tests {
    #[cfg(any(target_os = "linux", windows))]
    #[test]
    fn this_system_can_be_asked() {
        assert!(super::game_runs().is_some());
    }
}
