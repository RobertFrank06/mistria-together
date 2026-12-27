# Review: companion bridge, install, main, lan, report, MtIpc.gml

## 1. Proton on Linux: the companion refuses to start because of its own lock (high)
- Where: companion/src/paths.rs `data_dir_candidates` (Steam roots `.local/share/Steam` and `.steam/steam`, dedup is textual: `out.contains(&root)`), companion/src/lib.rs `lock_dirs` / `lock_dir`.
- Cause: `~/.steam/steam` is normally a symlink to `~/.local/share/Steam`, so one Proton ipc folder is listed twice under two names. `lock_dirs` opens `companion.lock` twice; the second `try_lock` (flock, per open file) gets WouldBlock even inside one process (checked with a two-open flock script).
- Steps: Linux, Windows build under Proton. Install, play once (the mod creates the ipc folder), log out and in (or reinstall).
- Effect: daemon exits with "another companion is already running"; systemd restarts it every 5 s for ever; the game says the helper is not running. `install` still reports success (systemctl restart of a simple service succeeds).
- Refutation tried: rescan skips folders that are already candidates, so the first session works (folder did not exist at start); lock_test.rs uses one path only. Native Linux, Windows and macOS builds have one path and are unaffected.
- Fix: canonicalize existing candidates and drop duplicates in `ipc_dirs` (or dedup in `lock_dirs` by canonical path).
- Test: tempdir with `a/` and symlink `b -> a`; `Companion::start` with both must succeed. Or HOME with a `.steam/steam` symlink and `ipc_dirs` yielding one entry.
- Confidence: high.

## 2. Folders missing at start are never locked, so a second companion is accepted (medium-low)
- Where: companion/src/bridge.rs:`rescan_dirs` (`if self.candidates.iter().any(|c| c.dir == dir) { continue; }`), companion/src/lib.rs `lock_dirs` (locks existing folders only).
- Cause: every candidate path is already in `candidates` from the start, so one whose folder appears later (the normal first install: companion first, mod's ipc folder after the first game run) is skipped by the only code that would lock it. `late_locks` only ever covers paths not known at start (beta sub-folders).
- Steps: fresh install; start the game once; then start `mistria-together daemon` a second time (terminal, or another autostart entry).
- Effect: both run. Both write link.json with different epochs and `clean_dir` deletes each other's batches: the game re-pairs about every quarter second and no session holds. The "already running" refusal never appears until the first daemon is restarted.
- Refutation tried: the log lock (`log_to_file`) only disables the second one's log file, it does not stop it.
- Fix: keep a locked flag per candidate; in `rescan_dirs` (and before the first write into a folder) lock any candidate that now exists and is unlocked; drop it if the lock is held.
- Test: start a Companion on a not-yet-existing folder, create it, wait > 5 s, then `lock_dir` on it must fail.
- Confidence: high (code), low frequency.

## 3. Bug report carries addresses in link.json and the user name in the logs (medium, privacy)
- Where a: companion/src/report.rs `ADDRESS_KEYS` / `sanitize`. link.json `detail` and `info_error` are free text with addresses ("connecting to 203.0.113.5:7777", "cannot reach ...", "cannot resolve ...", client.rs status calls) and are copied unmasked, although the module doc says addresses in these files are masked.
- Where b: report.rs `write` applies `tilde` only to versions.txt (X15). Companion logs ("game found (...) in C:\Users\<name>\AppData\..." bridge.rs scan_at, "also watching ...") and mod logs ("ready, ipc dir ...", "bug report written: ...") are added raw.
- Steps: join a friend by address (or fail to), press "Copy logs for a bug report", open the ZIP.
- Effect: the ZIP attached to a public issue shows the real user name (Windows/macOS: often the person's name) and the friend's address in game/link.json. The logs naming addresses is documented; the user name and link.json are not.
- Refutation tried: tests `addresses_are_masked` and `the_home_folder_is_not_named` cover only keys and the versions line.
- Fix: run every added text file through a "replace home prefix (both slash forms) with ~" step; add `detail` and `info_error` to the masked keys (or mask address-like tokens).
- Test: fake data dir under a fake HOME with a log line naming it and a link.json with `detail`; assert neither home nor address is in the ZIP.
- Confidence: high.

## 4. `install --data-dir <relative path>` is saved as typed (low-medium)
- Where: companion/src/install.rs `save_data_dir` (`dir.display().to_string()`), read by main.rs for `daemon` and `logs`.
- Steps: `mistria-together install --data-dir ../FieldsOfMistria`.
- Effect: the background copy starts with another working directory (systemd: home; Windows Run key: often System32), watches a folder that does not exist; the game says the helper is not running. Only the log says "waiting for the game to create it".
- Refutation tried: nothing canonicalizes between clap and the file.
- Fix: save `std::path::absolute(dir)?`.
- Test: `save_data_dir(Path::new("rel"))`, `saved_data_dir()` is absolute.
- Confidence: high.

## 5. Outside the listed files, but severe: text input limits are pixels, not characters (high)
- Where: mod/mt/gml/MtScreen.gml `mt_text_input` passes `_max` to the game's `text_input_popup(title, start, max_width, ...)`, which is a width in pixels (the game uses ARI_NAME_MAX_WIDTH 143). The typing code (anchor update) rejects a key when `string_width_font(str) > node.max_width`.
- Values: farmhand name 16 (MtFarm.gml:368), friend name 32, password 64 (MtScreen 321/476, MtFarm 313), chat 80 (MtScreen 602), addresses 253.
- Steps: join a farm as a new farmhand and type a name on a keyboard; or F9 > chat.
- Effect: farmhand name stops after about 2 letters, friend name about 5, password about 10, chat about a dozen (AGENTS.md says 80 characters); long host names do not fit. The box is drawn that narrow too.
- Refutation tried: rig `ui_type` answers the popup directly, so no scenario types; `set_max_characters` is used only when the language defines TextInputCharacterLimit.
- Fix: pass pixel widths (e.g. 143 names, ~250 others), or call `_p.name_input.set_max_characters(n)` after creating it and size the plate.
- Test: playtest tool, open each input, type real keys, screenshot.
- Confidence: high from the game code; not seen in a running game.

## 6. A failed control.json write is ignored (low)
- Where: mod/mt/gml/MtMenu.gml `mt_menu_set`, MtFarm.gml:216: the result of `mt_ipc_write` is dropped, `menu_mode` is set anyway.
- Steps: Windows, antivirus/indexer holds control.json (without delete sharing) or game.tmp at the moment of Host / Leave.
- Effect: the click does nothing; after "Leave" or "Stop hosting" the companion stays connected/hosting and the game never says so.
- Refutation tried: batches retry (`flush_fail`), game.json is rewritten every 30 frames; control.json has no resend.
- Fix: keep the pending text and retry from the tick / title chain until it lands (same nonce).
- Test: extend `dev_fail_writes` to control.json, press Stop hosting, expect link.json mode "off".
- Confidence: high in code, rare in practice.

## 7. Windows: install/uninstall kill every mistria-together.exe, a relay included (low)
- Where: companion/src/install.rs `install` and Windows `autostart` (`taskkill /F /IM mistria-together.exe`).
- Steps: run `mistria-together.exe relay` on a PC, then run Install.bat (update) there.
- Effect: the relay and everyone on it drop without a word. Linux only stops plain daemons (`is_plain_daemon_argv`).
- Fix: filter by command line or by the installed exe's path.
- Test: unit test of the filter. Confidence: high.

## Checked and found sound
- Sequence numbers: u64 in Rust, doubles in GML, restart at zero with each epoch/sid; no wrap in practice. Heartbeats are compared for change only.
- Changed clock: all timeouts use Instant (Rust) or frames/get_timer (GML); wall clock only for ids, log stamps, report name.
- Sleep and wake: a long sleep can end the pairing or connection (Windows counts sleep in Instant), and both re-pair with a new epoch and rejoin; no lasting fault found.
- Atomic writes: separate temp names per writer (game.tmp, <name>.tmp); Rust retries the rename; GML has the Windows delete-then-rename fallback; batch names are new each time; a reader seeing a momentarily missing control/link/game file just waits.
- Antivirus: undeletable l_ batches (probe), unreadable batches (30 tries, then new identity), g_ batches read with retry.
- Leftovers: batches, blobs and temp files are cleared at start and at pairing; uninstall removes link.json for all instances.
- OneDrive: game data is under %LOCALAPPDATA%, not synced. Only the report's Desktop may be the non-redirected %USERPROFILE%\Desktop on Known Folder Move machines (the full path is shown; not verified).
- Non-ASCII and spaces: start-hidden.vbs is UTF-16 with BOM, plist is XML-escaped, systemd/desktop Exec quoted, ZIP names flagged UTF-8, sharing names fit the 64-byte beacon limit at the game's name widths (estimate).
- Password removal from the config copy at any depth; non-JSON is left out; companion logs do not print passwords.
- Updating: running copy is stopped or renamed aside before replacing; macOS quarantine mark removed.
- Not verified: Windows/macOS firewall prompt timing (the companion binds UDP 7778 at login, so a prompt may appear before "first host" as the text says), VBScript availability on future Windows builds, GameMaker file_rename/file_delete behaviour on Windows.
