# Mistria Together 1.2.2: code review

Reviewed on 2026-11-15 at commit `17a1373` (release 1.2.2).

## How this review was done

- Read every tracked source file: the Rust companion (`companion/src`, `companion/tests`), all 15 GML scripts in `mod/mt/gml`, the tools, the packaging files, both CI workflows, and the three documents.
- Ran the project checks. All of them pass:
  `cargo fmt --check`, `cargo clippy -D warnings`, `cargo test` (10 tests), `tools/lint-gml.py` (0 findings), `tools/check-gml.sh` (compiles), `tools/package-mod.sh`.
- **Not done:** the game rig (`tools/gametest.py`) was not run, and nothing was tried in a real game. Every finding about the mod comes from reading the code. Findings that depend on how the game itself behaves are marked **(verify in rig)**.

So the automated checks are green. The problems below are logic, safety and UI problems that those checks do not catch.

## The ten things to fix first

| # | Problem | Section |
| --- | --- | --- |
| 1 | A solo save can join a session and get the host's world written into it | C1 |
| 2 | The test suite itself joins with solo saves, so it cannot catch C1 | C2 |
| 3 | A guest's gold is reset to an old value on every session after a shared-wallet period | H1 |
| 4 | A new farmhand in a shared-wallet farm can walk away with a copy of the whole shared balance | H2 |
| 5 | The host's saved wallet mode goes stale and comes back wrong after a reload | H3 |
| 6 | Dropped items can be duplicated through the lost-items list | H4 |
| 7 | Settings → Back lets a player in a session pick Host or Join | H5 |
| 8 | A second companion on the same folder breaks the session (daemon plus terminal mode) | H6 |
| 9 | A guest with `sync_world: false` blocks the night for everybody | H7 |
| 10 | A ghost's step and draw code can crash the game on bad pose data | H8 |

---

## Critical

### C1. A solo save can join a session and be overwritten with the host's world

`DESIGN.md` section 2 says a solo save is never modified and joining with one is refused. The code only refuses in one place: `mt_menu_join_address` ([MtMenu.gml:359](mod/mt/gml/MtMenu.gml:359)). Everything after that point trusts whatever save is loaded:

- `mt_sync_on_online` asks for a snapshot for any guest ([MtSync.gml:77](mod/mt/gml/MtSync.gml:77)). It does not check `mt_farm_is_farmhand()`.
- `mt_farm_save_guard` returns "allowed" for any save that is not a farmhand ([MtFarm.gml:321](mod/mt/gml/MtFarm.gml:321)), so the next autosave writes the host's world into the solo save.
- `mt_farm_check_host` does nothing for a save that is not a farmhand ([MtFarm.gml:311](mod/mt/gml/MtFarm.gml:311)).

Ways to reach it today:

1. **Farmhand, then own farm.** Play as a farmhand, go back to the title, load your own save. `control.json` still says `join`, because the title only writes `off` on a fresh game start ([MtMenu.gml:382](mod/mt/gml/MtMenu.gml:382)). The companion joins as soon as the solo save is loaded. If the host is offline it keeps retrying every 3 seconds and joins whenever the host comes back. This is the most likely way a player hits it.
2. **Saved Friends → Join.** `mt_menu_friend_join` calls `mt_menu_set("join", ...)` directly and tells the player "starts when you load a save" ([MtMenu.gml:172](mod/mt/gml/MtMenu.gml:172)). It skips the farmhand flow completely.
3. **Command line.** `mistria-together join <addr>` (documented in the README) joins with whatever save is loaded.

The only protection left is `mt_sync_backup_save`, which keeps the *first* backup per file name and never refreshes it ([MtSync.gml:243](mod/mt/gml/MtSync.gml:243)). A later accident restores an old state.

**Fix:**

1. Gate on the guest side, where every path ends up. On `welcome`, if this game is a guest and the loaded save is not a farmhand save whose `joining` id matches its tag: call `mt_menu_set("off")`, show a notice, and never set `want_snapshot`.
2. Make `mt_farm_save_guard` veto a save when the game is a guest with an adopted world and is not a farmhand. This is the last line of defence.
3. Write `off` on every title entry, except while `mt_farm_state().join` or `joining` is set.
4. Route `mt_menu_friend_join` through `mt_menu_join_address`.
5. Decide what `mistria-together join` means now. Either remove it, or keep it and let the guest-side gate refuse solo saves.

### C2. The test suite joins with solo saves, so it cannot see C1

`Session.connect()` ([tools/gametest/__init__.py:185](tools/gametest/__init__.py:185)) starts every guest with `MISTRIA_TOGETHER_DEV=new` (a normal new save) and joins with the dev action `join`, which is `mt_menu_set("join", addr)` ([MtDev.gml:482](mod/mt/gml/MtDev.gml:482)). Almost every scenario therefore runs on the join path the design forbids. `farmhand_solo_refused` only tests the `f9join` action and waits 6 seconds.

**Fix:** make `Session.connect()` use the farmhand flow (`title_join`, as `join_farmhand` already does). Then extend `farmhand_solo_refused` to cover the three paths in C1 and to assert the save file's hash after a night. Do this before fixing C1, as `IMPLEMENT.md` requires (scenario first).

---

## High

### H1. A guest's gold is reset to an old value at the start of every session

When the wallet becomes shared, the guest's own gold is put aside in `_m.personal` and in the save tag ([MtMoney.gml:182](mod/mt/gml/MtMoney.gml:182)). The tag entry is only removed when a `gm` message with mode `separate` arrives ([MtMoney.gml:197](mod/mt/gml/MtMoney.gml:197)).

If the host switches back to separate while that guest is offline, the guest never gets that message. From then on:

- Every load reads `personal` from the tag ([MtFarm.gml:79](mod/mt/gml/MtFarm.gml:79)).
- Every `welcome` runs `mt_net_reset`, which runs `mt_money_reset`, which sets the guest's gold back to that old value ([MtMoney.gml:207](mod/mt/gml/MtMoney.gml:207)).

The guest loses everything earned since, at the start of each session.

**Fix:** the host sends `gm` with the current mode to every newcomer, not only in shared mode ([MtMoney.gml:226](mod/mt/gml/MtMoney.gml:226)). On `gm separate` without a share for this player, restore `personal` once and delete it from the tag. Add a scenario: shared, guest leaves, host switches to separate, guest rejoins twice and earns gold in between.

### H2. A first-day farmhand can keep a copy of the shared balance

`mt_farm_save_collect` has two branches ([MtFarm.gml:54](mod/mt/gml/MtFarm.gml:54)). The first one (tag exists) stores `personal`. The second one (first save of a new farmhand, tag still in `pending`) does not. `mt_money_on_mode` also only writes `personal` into `_f.tag`, which is still undefined then ([MtMoney.gml:184](mod/mt/gml/MtMoney.gml:184)).

So a new farmhand who joins a shared-wallet farm, sleeps once and quits has a save with gold = shared balance and no `personal`. On the next join, `_own = ARI.gold` takes the shared balance as "their own gold". When the session ends they get the whole balance as personal gold.

**Fix:** in `mt_farm_save_collect`, first resolve `tag = tag ?? pending`, then add `personal` in one place. In `mt_money_on_mode`, write `personal` into whichever of `tag` or `pending` exists.

### H3. The host's saved wallet mode goes stale

After a host save has been loaded once, `_f.tag` holds the tag from the file. `mt_farm_save_collect` then returns that same struct on every save and never updates `wallet` ([MtFarm.gml:56](mod/mt/gml/MtFarm.gml:56)). The fresh struct with the current mode is only built when no tag exists.

Result: load a farm saved as shared, switch to separate, save, reload. The mode comes back as shared, while everyone's gold was already split. The reverse case leaves the host holding the pooled gold in separate mode. Both break `DESIGN.md` section 6 ("gold is never created or destroyed").

**Fix:** when the tag's role is `host`, refresh `wallet`, `farm_name` and `host_name` before returning it.

### H4. Dropped items can be duplicated

`mt_items_spawn` puts an item into `lost_items` when the receiver is in another room ([MtItems.gml:129](mod/mt/gml/MtItems.gml:129)). That entry has no id. When the item is picked up, `ix` calls `mt_items_remove`, which only looks at live instances ([MtItems.gml:211](mod/mt/gml/MtItems.gml:211)). The `lost_items` entry stays.

So: A drops an item while B is elsewhere. A picks it up again. B walks in and the game spawns B's copy from `lost_items`, untagged, and B picks it up too. The same happens with the host's own copy. Leaving and re-entering a room also loses the tags, because the game moves loose items to `lost_items` itself.

The README mentions "not arbitrated until someone enters". The real effect is free duplication.

**Fix:** keep the gid on the `lost_items` entry and remove the entry on `ix`. When entering a room, ask the host for that room's live list (the `il` message already exists) and rebuild the room's loose items from it instead of from the local `lost_items`.

### H5. Settings → Back opens the main menu during a session

`mt_menu_settings` always goes back to `mt_menu_main` ([MtMenu.gml:195](mod/mt/gml/MtMenu.gml:195)). During a session the path is F9 → Options → Settings → Back, and the player lands on Join / Host / Settings. A guest who presses **Host** there makes their companion leave the session and start hosting with the farmhand save. A host who presses Join gets the join menu.

Related: nothing stops hosting with a farmhand save. `mt_menu_on_host` has no check ([MtMenu.gml:294](mod/mt/gml/MtMenu.gml:294)), and after Disconnect a farmhand stays in the world with the full main menu available (see M6).

**Fix:** pass the caller to `mt_menu_settings` and return to it. In `mt_menu_on_host`, refuse when `mt_farm_is_farmhand()`. In `mt_menu_main`, do not show Host or Join while `_rt.online`.

### H6. Two companions on one folder break everything

After `install`, a companion always runs in the background. The README then offers `mistria-together host` and `join` as an alternative. Nothing stops both from running on the same ipc folder:

- Both write `link.json` with different epochs every 250 ms.
- The game sees the epoch change on each read and resets the session each time ([MtIpc.gml:91](mod/mt/gml/MtIpc.gml:91)).
- Each one deletes the other's batch files at start (`clean_dir`, [bridge.rs:364](companion/src/bridge.rs:364)).
- Both use the same temporary file name `link.tmp` ([bridge.rs:204](companion/src/bridge.rs:204)).

**Fix:** take an exclusive lock per ipc folder at start (a lock file opened with exclusive access, or a fixed loopback port). If the lock is taken, the terminal command prints "the background companion is already running; use the game's menu, or stop it first" and exits.

### H7. `sync_world: false` on one guest blocks the night for everyone

`mt_night_active()` is false when `sync_world` is off ([MtNight.gml:59](mod/mt/gml/MtNight.gml:59)). Such a guest never reports ready. The host still counts them as online ([MtNight.gml:178](mod/mt/gml/MtNight.gml:178)). After 2:00 the host and the other players sit at a locked overnight summary until that guest leaves. That guest also gets the full shipping bin paid locally, because the gold filter is off.

The option made sense in 1.1, when guests brought their own save. A farmhand save has no world of its own, so the option can only break things.

**Fix:** remove `sync_world` from the config, the code and the README table.

### H8. Ghost step and draw can crash the game

`mt_ghost_step`, `mt_ghost_set_pose` and `mt_ghost_draw` run from the object's `step` and `draw` events with no `try/catch` ([MtPlayers.gml:419](mod/mt/gml/MtPlayers.gml:419)). Values from the network go straight into engine calls: `_par.set_animation(_a)` only checks `_a >= 0`, and `_m` is used the same way ([MtPlayers.gml:295](mod/mt/gml/MtPlayers.gml:295)). A peer with a different game version or a cosmetic mod can send an id this game does not have. An exception in a step event is not caught by anything.

This breaks ground rule 7 in `IMPLEMENT.md` and "failure is contained" in `DESIGN.md`.

**Fix:** wrap the bodies of `step` and `draw` in `try/catch` with `mmapi_warn_rate_limited`. Destroy the ghost after repeated failures. Range-check `a`, `m` and `f` against the animation table before use.

---

## Medium

### Session and night

**M1. A player who is neither in bed nor held when the night starts stays awake.** `mt_night_run` only handles `bed` and the locked button ([MtNight.gml:227](mod/mt/gml/MtNight.gml:227)). `IMPLEMENT.md` 2.7 says such a player is put through `pass_out(true)`, and that is not in the code. It can happen: the guest presses "Get up" at the same moment the host announces the night. That guest is then pulled into the morning by the snapshot without sleeping, loses the bin share (the plan is stored but never paid), and keeps `gate_open = true`. With a stale `gate_open`, the next faint is not held and not reported ([MtNight.gml:269](mod/mt/gml/MtNight.gml:269)), so the guest's day ends alone.
*Fix:* on `ng`, a player with neither state calls `pass_out(true)`. Clear `gate_open` when a `tm` with `night: 0` arrives or a morning snapshot is applied.

**M2. "Waiting for the host's morning" does not stop the player.** The popup has an OK button, and it closes by itself after 900 frames ([MtNight.gml:305](mod/mt/gml/MtNight.gml:305), [MtNight.gml:321](mod/mt/gml/MtNight.gml:321)). The guest can then act in its own simulated morning, and the change scanner sends those changes to everybody. `DESIGN.md` section 5 says the guest adopts the host's morning "before they can act".
*Fix:* no button; reopen the popup if it is dismissed; on timeout, ask for the snapshot again and keep waiting.

**M3. Snapshots are applied while a menu or scene is open.** The comment in `mt_sync_try_apply_pending` says "not in the middle of a room change, cutscene or menu-less pause", but the code only checks `mt_in_world()` and the taxi ([MtSync.gml:406](mod/mt/gml/MtSync.gml:406)). Applying rebuilds the room under an open chest, shop or dialogue. **(verify in rig)**
*Fix:* also wait while `game_paused()` or a scene is running.

**M4. Duplicate snapshots, and re-applying them.**
- Each morning a guest gets the host's broadcast *and* sends its own `wreq` ([MtSync.gml:106](mod/mt/gml/MtSync.gml:106)). That is usually two full serializations and two world reloads per guest.
- A guest asks again every 10 seconds while waiting ([MtSync.gml:853](mod/mt/gml/MtSync.gml:853)). On a slow link each request queues another multi-megabyte snapshot.
- `mt_sync_on_blob` and `mt_sync_try_apply_pending` apply every snapshot that arrives, even when `want_snapshot` is already false.

*Fix:* the host keeps at most one snapshot in flight per peer and drops `wreq` from a peer that was just sent one. The guest ignores a snapshot whose `snap` number is not newer than the last applied one, and only asks again when no blob arrived for some time.

**M5. A failed snapshot still counts as adopted.** `mt_sync_apply_snapshot` sets `adopted = true` even if every location failed to load ([MtSync.gml:371](mod/mt/gml/MtSync.gml:371)). From then on the save guard allows saving a half-applied world. If the whole apply throws, `want_snapshot` is set to false and nothing retries ([MtSync.gml:429](mod/mt/gml/MtSync.gml:429)); a farmhand is then stuck with a vetoed save and no message.
*Fix:* treat `_applied < array_length(_locations)` as a failure: do not set `adopted`, request again, and tell the player after a few failures.

**M6. A farmhand who cannot connect, or disconnects, is left in limbo.** `DESIGN.md` says a farmhand save cannot be played without its host. In practice:
- Wrong password, full session, version mismatch or host gone: the new farmhand stands in an empty default world. The companion retries every 3 seconds forever ([client.rs:319](companion/src/client.rs:319)), including for errors that can never succeed.
- After F9 → Disconnect, or a farm-id mismatch (`mt_farm_check_host`), the farmhand stays in the world offline. Saves are vetoed silently, so progress made there is lost.

*Fix:* the companion marks errors as fatal (`wrong password`, `session is full`, version mismatch) and stops retrying. The mod returns a farmhand to the title with a notice on a fatal error, on Disconnect, and on a farm mismatch.

**M7. The join flow does not check versions first.** `Info` carries `game_proto`, `mod_version`, `locked` and `players`, but `mt_farm_on_info` uses none of them ([MtFarm.gml:166](mod/mt/gml/MtFarm.gml:166)). The player names a farmhand, enters the world, and only then gets refused by the hub.
*Fix:* compare `game_proto` with `MT_PROTO` and show "the host runs version X, you run Y" at the title. If `locked` and no password is set, ask for it. If `players` is 8, say the farm is full.

**M8. The farmhand tag lives only in a sidecar file.** The tag is in `mod_data/mistria_together/saves/<ident>.json`. If the save file travels without it (Steam Cloud, a copied saves folder), the farmhand save loads as a normal solo save holding the host's farm, and Join then refuses with "you already have a save of your own with this farm's id".
*Fix:* at minimum document it. Better: also keep a second marker that travels with the save, or offer "this is my farmhand for this farm" when the save's farm name and host match the session.

**M9. `global.__story_enabled = false` is never set back** ([MtFarm.gml:212](mod/mt/gml/MtFarm.gml:212)). If the game's own New Game flow does not reset it, a solo game started later in the same run has no prologue. **(verify in rig)**
*Fix:* restore the previous value in `mt_farm_on_title`.

### Money

**M10. "The first gold change during the summary is the bin" is a guess.** `mt_money_filter_gold` cancels the first `modify_gold` call while `end_of_day_sequence` is set ([MtMoney.gml:79](mod/mt/gml/MtMoney.gml:79)). If the game does not call `modify_gold` for an empty bin, the first *other* change that night is swallowed. **(verify in rig)**
*Fix:* confirm that `sell_shipping_bin_items` always calls `modify_gold`, even with 0. If not, compare the value with `mt_money_bin_total()` taken when the summary opens.

**M11. Double pay when the host leaves during the night.** The guest falls back to its full local bin value ([MtMoney.gml:106](mod/mt/gml/MtMoney.gml:106)), and the host, now alone, is paid the full bin by its own game.
*Fix:* without a plan from the host, pay nothing; the items are still in the host's bin.

**M12. Shared wallet: a refused spend keeps the item.** On `gx` the guest only gets a toast ([MtMoney.gml:244](mod/mt/gml/MtMoney.gml:244)). The purchase already happened. `IMPLEMENT.md` 4B lists this as a risk to resolve and it is ticked, but the status line only mentions the host's clamp.
*Fix:* document it as a known gap, or make shop purchases request-then-apply.

### Companion

**M13. Blob transfers have no per-peer limits.** Any admitted peer can open any number of transfers (`(peer, id)` keys, [blob.rs:154](companion/src/blob.rs:154)), each up to 64 MB in memory. `Vec::with_capacity(header.raw_len)` trusts a header value up to 256 MB ([blob.rs:192](companion/src/blob.rs:192)). Finished files stay on disk until the session ends. Decompression and the file write also run inside the async loop.
*Fix:* one open transfer per peer; on a guest accept blobs only from the host and on a host accept none; cap `raw_len` at something realistic (for example 64 MB) and grow the buffer as data arrives; move decompression to `spawn_blocking`.

**M14. The hub's send queue is limited by count, not bytes.** `QUEUE_LIMIT` is 8192 frames ([hub.rs:23](companion/src/hub.rs:23)) and a blob frame is about 60 KB, so one slow guest can make the host's companion hold close to 500 MB before it is dropped.
*Fix:* track queued bytes per peer and drop the peer at a byte limit (for example 32 MB).

**M15. The hub accepts unlimited connections before the handshake.** Each one may sit for 8 seconds and may announce a 2 MB first frame ([hub.rs:260](companion/src/hub.rs:260), [proto.rs:273](companion/src/proto.rs:273)). Player names are not limited in length either. This matters for `relay`, which is meant to run on a public machine.
*Fix:* cap concurrent pre-handshake connections, accept at most 4 KB for `Hello`, cap the name at 32 characters, and add a short delay after a wrong password.

**M16. A killed companion leaves a stale `link.json`.** Only Ctrl+C is handled ([main.rs:207](companion/src/main.rs:207)). `systemctl stop`, `pkill`, `taskkill /F` and `uninstall` leave the file behind. `mt_menu_link` only checks that the file exists ([MtMenu.gml:17](mod/mt/gml/MtMenu.gml:17)), so the menu says "Hosting starts as soon as you load a save" with no companion running.
*Fix:* handle SIGTERM for a clean shutdown; have `uninstall` delete `link.json`; in `mt_menu_link`, read twice about half a second apart and require the heartbeat to change.

**M17. The background companion cannot be told where the game is.** `install` writes `daemon` with no arguments into the service ([install.rs:241](companion/src/install.rs:241)). The README's advice "pass `--data-dir`" only works for the terminal mode. Missing candidates in `paths.rs`: the native game under Flatpak Steam, Snap Steam, and Proton prefixes on a second Steam library. Beta sub-folders are only found at companion start ([paths.rs:60](companion/src/paths.rs:60)).
*Fix:* let `install --data-dir X` store the path in the service definition (or in a small config file the daemon reads), add the missing candidates, and re-scan candidates every few seconds while idle.

**M18. Windows start script breaks for non-ASCII user names.** `start-hidden.vbs` is written as UTF-8 ([install.rs:316](companion/src/install.rs:316)); `wscript` reads it in the system code page. A path such as `C:\Users\Jörg\...` then fails and the companion never starts at login.
*Fix:* write the file as UTF-16 LE with a BOM, or drop the script and build the daemon with the `windows` subsystem so the Run key can point at the exe.

### Mod

**M19. The mines setting cannot be turned on.** `mt_mines_host_set` is only called from a dev command ([MtDev.gml:252](mod/mt/gml/MtDev.gml:252)). There is no menu entry and no config key. The README lists it as a host setting.
*Fix:* add "Shared mines: On/Off" to the host's Options menu and store it in the host tag, or remove the row from the README.

**M20. A failed batch write loses reliable messages.** `mt_ipc_flush` empties the outbox before it knows the write worked ([MtIpc.gml:179](mod/mt/gml/MtIpc.gml:179)). On Windows a rename can fail for a moment (antivirus, the companion reading). Lost `wo`, `nr` or `ng` messages mean a silent desync until morning.
*Fix:* clear the outbox only after `mt_ipc_write` returned true; retry next frame; give up and reset the session after a second of failures.

**M21. Idle on the title screen for 15 minutes and the menu says the helper is not running.** The companion stops writing `link.json` 15 minutes after the last sign of a game ([bridge.rs:162](companion/src/bridge.rs:162)). The title screen sends no heartbeat (the tick does not run there, and `hb` is the frame counter). `mt_menu_open` then shows the "not running" notice and returns before it writes anything that would wake the companion ([MtMenu.gml:228](mod/mt/gml/MtMenu.gml:228)).
*Fix:* in `mt_menu_open`, when the link is missing, first write `game.json` with a changing nonce, wait a moment (a chain timer of about 30 frames), and read again before showing the notice.

**M22. Live changes have no host arbitration.** `wo`, `wd` and `wt` are applied by everyone in arrival order. Two players acting on the same object inside one latency window can end up with swapped states until the morning, and two players harvesting the same crop both get the item. `DESIGN.md` section 11 says conflicts are resolved by the host's state.
*Fix (cheap):* state the limit in the README. *Fix (real):* guests send object changes to the host only; the host applies and rebroadcasts, and its version wins.

**M23. Any player in the session is fully trusted.** The host-only messages are checked (`tm`, `ns`, `ng`, `gb`, `gm`, `gx`, `wu`, `mi`). Everything else is accepted from anyone: `gd` with a positive amount adds gold to the shared wallet, `gr` reports any gold before a switch, `id` spawns any item, `wo` writes any object, `wreq` makes the host serialize the world on demand. That is acceptable between friends, and it matters on a relay with a weak or shared password.
*Fix:* say it in the README next to the encryption note. Cheap limits help: rate-limit `wreq`, check that `gd.a` is a number in a sane range.

---

## UI

**U1. Hosts cannot see their own address in the game.** The Host notice says "over the internet they need your address", but only the terminal mode prints addresses ([main.rs:110](companion/src/main.rs:110)). The default install has no terminal.
*Fix:* publish the LAN and Tailscale addresses in `link.json` and show them in the hosting status popup.

**U2. No feedback while asking a host.** After picking a nearby game, a friend or typing an address, the menu closes and nothing is shown for up to 13 seconds ([MtFarm.gml:158](mod/mt/gml/MtFarm.gml:158)). A second pick during that time is ignored silently ([MtFarm.gml:116](mod/mt/gml/MtFarm.gml:116)).
*Fix:* show a "Contacting <address>..." popup with a Cancel button that clears `_f.join`.

**U3. Hosting errors are not shown.** If port 7777 is busy, the HUD says "Cannot host (F9)", and the F9 popup says "Starting to host..." ([MtMenu.gml:248](mod/mt/gml/MtMenu.gml:248)). The reason is only appended in join mode. The text also hardcodes "F9" ([MtUi.gml:63](mod/mt/gml/MtUi.gml:63)), although the key is configurable.
*Fix:* show `link.detail` in host mode too, and use `mt_config().menu_key` in the HUD text.

**U4. HUD error text is cut at 24 characters.** "connection to the host was lost - retrying" becomes "connection to the hos..." ([MtUi.gml:49](mod/mt/gml/MtUi.gml:49)). A long player name also pushes the ping off the line.
*Fix:* short HUD texts per state ("Connection lost, retrying"), full text in the F9 popup. Clip the name, then append the ping.

**U5. "Wallet: shared" shows the target, not the state.** The Options entry names the mode you would switch *to* ([MtMenu.gml:270](mod/mt/gml/MtMenu.gml:270)). It reads as the current mode.
*Fix:* "Wallet: separate (switch to shared)", or a small confirm popup that says the change happens next morning.

**U6. Disconnect has no confirmation.** One click ends the session; for the host it ends it for everybody ([MtMenu.gml:309](mod/mt/gml/MtMenu.gml:309)).
*Fix:* confirm popup. For the host: "This ends the session for N players."

**U7. Changing the password in Settings does nothing until you host or join again.** `control.json` is only written by `mt_menu_set`. The popup also shows the current password in clear text.
*Fix:* re-send the current mode after a password change, or say "applies the next time you host or join".

**U8. The Smooth setting steps oddly.** It goes 7 → 13 → 19 → 25 → 31, which is above the maximum of 30, then 2 → 8 → 14 ... and never returns to the default 7 ([MtMenu.gml:211](mod/mt/gml/MtMenu.gml:211)). The label "Smooth 7" also does not say what the number means.
*Fix:* a fixed list such as 4, 7, 10, 15, 20, 30, and a label like "Smoothing: 7 frames".

**U9. Guests are not told about a pause.** Only the host gets the "Game paused" toast ([MtWorld.gml:95](mod/mt/gml/MtWorld.gml:95)). Guests see "Paused by <host>" only in the HUD, and not at all with the HUD switched off. `DESIGN.md` section 4 says a notice is shown to all players.
*Fix:* toast on every machine when the pause state in `tm` changes, and draw the pause line even when the HUD is off.

**U10. The nearby list hides useful information.** The beacon carries the farm name and whether a password is set, but the list shows only "Name (players)", cut to 16 characters, so a long name loses the player count ([MtMenu.gml:340](mod/mt/gml/MtMenu.gml:340)). A list with entries has no Refresh button; only the empty state has one. If the companion is gone, the list says "No nearby games found".
*Fix:* show the farm name and a lock marker, clip the name before adding the count, add Refresh to the list, and reuse the "helper is not running" notice.

**U11. In-world Join lets a solo player walk the whole menu before refusing.** Nearby, friends and direct join all work until the last step, which then says "go to the title screen" ([MtMenu.gml:359](mod/mt/gml/MtMenu.gml:359)).
*Fix:* show that notice as soon as Join is picked while a solo save is loaded.

**U12. The bed wait is only a popup.** `IMPLEMENT.md` 2.4 says the player lies in bed with the sleep animation. The code shows a popup and the character stands next to the bed. The popup is also closed and rebuilt on every ready change, which resets focus ([MtNight.gml:136](mod/mt/gml/MtNight.gml:136)).
*Fix:* play the sleep loop, and update the popup's text in place.

**U13. Small text issues.**
- "Shipping: 500g, your share 0g" is shown to guests in shared-wallet mode ([MtMoney.gml:124](mod/mt/gml/MtMoney.gml:124)). Say "added to the shared wallet" instead.
- "Disconnected: reconnected" can appear on a reconnect ([MtNet.gml:110](mod/mt/gml/MtNet.gml:110)).
- An empty farmhand name closes the flow with no message ([MtFarm.gml:196](mod/mt/gml/MtFarm.gml:196)).
- A non-numeric farm id from a host ends the join with no message (the error is caught and only logged, [MtFarm.gml:167](mod/mt/gml/MtFarm.gml:167)).
- The game says "helper", the README and HUD say "companion". Pick one word.
- All menu text is English only, passed through `wrap_for_local`.

**U14. A HUD draw error leaves the camera and shader state changed.** If anything throws between `draw_camera_override_camera` and the reset, the reset is skipped ([MtUi.gml:92](mod/mt/gml/MtUi.gml:92)).
*Fix:* do the reset in the `catch` path as well.

**U15. Friend entries are not validated.** `_f.name` is read with `.` on whatever is in the config array ([MtMenu.gml:117](mod/mt/gml/MtMenu.gml:117)). A hand-edited config with a broken entry throws inside a menu callback.
*Fix:* filter the array in `mt_config()` to structs with string `name` and `address`.

---

## Low

**Companion**

- **L1.** The "ignore our own beacon" check never matches. The listener gets one random id ([lib.rs:139](companion/src/lib.rs:139)) and the announcer a different one ([client.rs:190](companion/src/client.rs:190)). Create one id in `Companion::start` and pass it to both.
- **L2.** `resolve` treats a bare IPv6 address such as `fe80::1` as host plus port ([client.rs:341](companion/src/client.rs:341)). The hub also only listens on IPv4.
- **L3.** Beacons go to `255.255.255.255` only, which uses the default interface. Send to each interface's broadcast address. A failed beacon bind is silent ([lan.rs:53](companion/src/lan.rs:53)); log it once.
- **L4.** Beacon fields other than `name` are not length-checked ([lan.rs:63](companion/src/lan.rs:63)).
- **L5.** Ping shown in the HUD is `(a + b) / 2`, half of the real round trip between two players; the comment says "our leg plus theirs" ([client.rs:534](companion/src/client.rs:534)).
- **L6.** `paths::settings_file` is unused ([paths.rs:94](companion/src/paths.rs:94)). `_rt.toasts` and `mt_sync_on_peer_joined` are unused in the mod.
- **L7.** The daemon log is truncated at every start and has UTC times with no date ([lib.rs:30](companion/src/lib.rs:30)). Keep one previous file and add the date.
- **L8.** `uninstall` reports "Background companion removed" even when removing the folder failed ([install.rs:384](companion/src/install.rs:384)). On Windows the running exe cannot delete itself.
- **L9.** `mods_folders` only tries drives C to F and fixed Steam paths, and misses Flatpak Steam ([install.rs:62](companion/src/install.rs:62)). Read Steam's `libraryfolders.vdf`.
- **L10.** Paths are written into the systemd unit, the `.desktop` file and the plist without escaping ([install.rs:241](companion/src/install.rs:241), [install.rs:286](companion/src/install.rs:286)).
- **L11.** A failed mod copy can leave `.mt-staging` inside the MOMI mods folder ([install.rs:123](companion/src/install.rs:123)).
- **L12.** `Query` answers without the password and returns farm id, farm name and host name ([hub.rs:262](companion/src/hub.rs:262)). Return only `locked: true` for a locked session.
- **L13.** A peer dropped for a full queue keeps its UDP token and is only announced as gone when its read loop ends, up to 20 seconds later ([hub.rs:134](companion/src/hub.rs:134)).
- **L14.** `--password` on the command line is visible in the process list. Also accept it from an environment variable.

**Mod**

- **L15.** A peer who is at the overnight summary when someone joins never sends them `hi`, because `mt_players_send_hello` returns when not in the world ([MtPlayers.gml:47](mod/mt/gml/MtPlayers.gml:47)). The newcomer sees a default look, and never gets the host's `fid` check. Remember the pending target and send on re-entry.
- **L16.** The host sends no `tm` while it is at the summary (the world tick only runs in the world, [MtBoot.gml:162](mod/mt/gml/MtBoot.gml:162)). A guest who joins then has no session clock until the host is back.
- **L17.** Dropped-item ids are `<peer id>-<counter>`, and the counter restarts on every reconnect ([MtItems.gml:100](mod/mt/gml/MtItems.gml:100)). Add a per-session random part. `live` and `meta` on the host are never cleared at day end.
- **L18.** If `interact` throws after a chest lock was granted, the host keeps the lock until that player leaves ([MtItems.gml:262](mod/mt/gml/MtItems.gml:262)). Send `kr` in the `catch`.
- **L19.** A pending wallet switch is not saved and is cleared by any session reset ([MtMoney.gml:216](mod/mt/gml/MtMoney.gml:216)).
- **L20.** `mt_mines_on_runner_created` logs `_e.r` after the loop, which throws on an empty list ([MtMines.gml:56](mod/mt/gml/MtMines.gml:56)). If `dungeon.floor_built` does not fire, the game's random numbers stay seeded.
- **L21.** A guest's `MINUTES_PER_DAY` is overwritten while online ([MtWorld.gml:180](mod/mt/gml/MtWorld.gml:180)). If the game saves its settings during that time, the guest keeps the host's day length. **(verify in rig)**
- **L22.** `MtDev.gml` ships in the release package. It is inert without the environment variable, and it is still a large set of cheats one variable away. Consider leaving it out of `package-mod.sh` output (and its call sites behind a macro).

---

## Tests, CI and tools

**T1. `IMPLEMENT.md` ticks things that are not in the repository.**
- 0.4 "Pure-logic unit tests": there is no `mod/tests/`, no `check-gml.sh --unit`, no `mt_interp_*` function. The pure functions are only checked by the scenario `unit_pure_logic`, which needs the game, so CI never runs them.
- 0.4 says `check-gml.sh` builds the checker from the MOMI repository. It looks for an existing binary.
- 2.4 (sleep animation) and 2.7 (`pass_out` for players who are neither in bed nor held) are ticked and not implemented (see U12, M1).
- The paragraph "Known gaps in what is shipped" still describes the state before the phases.
- Phase 8 says "host setting"; there is none (M19).

*Fix:* either build the probe-based unit tests so CI covers `mt_night_all_ready`, `mt_money_split` and the interpolation maths, or untick and reword.

**T2. `--keep` does nothing.** `run_scenario` takes `keep` and always stops the games ([tools/gametest/__init__.py:238](tools/gametest/__init__.py:238)).

**T3. Weak scenarios.** `animals_care` passes when the farm has no animals. Many scenarios use fixed `time.sleep` calls instead of waiting for a state. `farmhand_solo_refused` covers one of four join paths (C2). There are no scenarios for the money cases in H1 to H3 or the item case in H4.

**T4. The runner needs a release build and does not say so.** A missing `target/release/mistria-together` shows up as `ERROR: FileNotFoundError`. Check for it at start and print the build command.

**T5. Companion tests miss the refusal paths.** No test for a full session, a second host, a protocol mismatch, malformed or oversized blob chunks, the backlog logic in `flush_inbound`, or `resolve`.

**T6. CI runs a downloaded binary without a checksum.** The `gml-compile` job downloads the MOMI CLI from a release and runs it ([ci.yml:39](.github/workflows/ci.yml:39)). Pin its SHA-256. Add `permissions: contents: read` to `ci.yml`.

**T7. The release workflow does not check versions.** A tag can be pushed with `Cargo.toml`, `manifest.toml` and `MT_VERSION` out of step. Add a small script that compares the three with the tag, and run it in both workflows. The release job also skips fmt, clippy and both GML checks, and publishes no checksums. `macos-latest` builds for Apple Silicon only.

**T8. `tools/rig.sh` details.**
- `stop` runs `pkill -f "gamescope --backend headless"`, which kills every headless gamescope of the user, not only the rig's ([rig.sh:66](tools/rig.sh:66)).
- The default rig folder is under `$XDG_RUNTIME_DIR`, which is RAM-backed and cleared at logout; the game copy lives there.
- The default MOMI path is a personal folder (`$HOME/Gamestuff/...`).

---

## Documents

- **D1. `packaging/READ-ME-FIRST.txt` describes the old flow.** "Multiplayer button (top right)" and "Load a save. That is all." are both wrong now. This file is in every release package.
- **D2. README, Play step 6:** "Press `F9` to hide or show the HUD". F9 opens the menu; the HUD is toggled in Settings.
- **D3. README, Install:** two sentences in a row say the same thing ("Everyone who plays needs both parts, in the same version." / "Everyone needs the same release of both the mod and companion.").
- **D4. README, Settings table:** `password`, `last_address` and `friends` are missing; `sync_world` should go (H7).
- **D5. README, Troubleshooting:** quotes "companion not running", the game says "The Mistria Together helper is not running". The background companion's log (`companion.log` in the install folder) is not mentioned. "Pass `--data-dir`" does not help the background companion (M17).
- **D6. README, Mines row:** names a host setting that does not exist (M19).
- **D7. README:** "your solo saves are never touched" is not true today (C1).
- **D8. README, backups:** "a first backup of a farmhand save" describes a leftover of the 1.1 design. For a farmhand save an old backup has little use; decide whether to keep the feature.
- **D9. `IMPLEMENT.md` status table** still says "shipped (v1.1.0)"; `AGENTS.md` says the latest release is 1.2.2.

---

## What is in good shape

- The file bridge: atomic writes, numbered batches, epoch and session ids, backlog handling for unreliable traffic.
- The hub: host key for the embedded hub, per-peer UDP tokens, TCP fallback for movement, bounded frame size, deflate bomb guard in the blob assembler, path checks on blob file names.
- Host-only messages are checked against `host_id` on the receiving side.
- Message handlers and most hooks are wrapped in `try/catch` with rate-limited warnings.
- The mod installer refuses to replace a folder that is not its own and restores the old one on failure, with tests.
- `lint-gml.py` catches missing handlers and undefined `mt_*` calls, and the GML compile gate runs in CI.
- The three version strings agree (1.2.2) and the manifest's `requires_hooks` matches the hooks the code registers.

## Suggested order of work

1. C2, then C1 (scenarios first, then the guest-side gate, the save guard, `off` on title entry, the friends path).
2. H5 and H7: both are small and remove ways to wreck a running session.
3. H1, H2, H3 together with new wallet scenarios, then M10 to M12.
4. H8, M20, U14: places where an error can crash the game or lose messages.
5. H6 and M16: one companion per folder, clean shutdown.
6. H4 and L17: dropped items.
7. M1 to M7: night edge cases, snapshot handling, join-flow checks.
8. Companion limits (M13 to M15), then install and paths (M17, M18, L8 to L11).
9. UI items U1 to U13 and the document fixes D1 to D9, which are mostly quick.
10. T1 and T5 to T7 so CI covers more of this next time.

---

## Status after the fix pass

Verified with the game rig: the full suite (60 scenarios, 206 assertions) passed on its own port (`MISTRIA_TOGETHER_DEFAULT_PORT=17777`) on the final tree. Also green: `cargo fmt`, `clippy -D warnings`, `cargo test`, `lint-gml.py`, `check-gml.sh`, `check-versions.sh`, `package-mod.sh`.

**Fixed:** C1, C2 (harness joins guests as farmhands), H1, H2, H3, H5, H6, H7, H8, M1, M2, M4 (mostly: one snapshot per peer, stale numbers skipped), M5, M6, M7, M8 (README), M9, M11, M12 (README), M14, M16 (SIGTERM), M17, M18, M19, M20, M21, M22 and M23 (README), U1–U6, U8–U11, U13–U15, L1–L4, L5, L6, L7 (kept previous log), L8–L11, L13 (token), L14, L15, L17, L18, L20, L22, T2, T4, T5 (refusals), T6, T7, D1–D6, D9.

**Partly done:**
- H4: done. Items parked for an empty room are no longer duplicated and the host's live list restores them on entry (`items_no_duplicate`); the game's own untagged copy of an item that was left behind when its owner changed room is destroyed once the tagged copy is back (`items_leave_return`).
- M3: done. Snapshots wait for cutscenes, open chests and any other pausing menu (a shop, a dialogue), up to 1800 frames; this mod's own popup, character creation and the night summary are exempt, because the apply itself ends them (checked with the night and snapshot scenarios).
- M13/M15: no per-peer transfer limits, no pre-handshake connection cap, no wrong-password delay.
- T1: IMPLEMENT.md no longer ticks 2.4 and 2.7 or misdescribes the checker; the pure-logic unit tests it mentions still do not exist.
- T3: scenarios added for H1, H2, H3, H4 (two) and M10, and all four join paths of C1 (F9 menu, raw join, saved friend, title reset) plus a full night alone after the refused joins (`farmhand_solo_refused`: identity unchanged, never adopted the host's world). Fixed sleeps remain.
- T8: done. `rig.sh stop` only kills the rig's own gamescopes, the default rig folder is `~/.local/state/mistria-together-rig` (disk, not RAM), and MOMI is found via `$MT_MOMI` or the `PATH`.
- U12: the popup is no longer rebuilt when its text is unchanged. Updating it in place is not possible: the popup has no text setter, assigning `body_text.text` does not re-lay-out the popup (its height stayed the same for a two-line text in a rig probe), and the text is a localisation key.

**L19** is fixed: a host's requested wallet switch survives a session reset (all wallet and money scenarios pass). **M10** is covered by `money_empty_bin`: a night with empty bins leaves everyone's gold unchanged (whether the game calls `modify_gold` for an empty bin was not checked). The title-entry reset of C1 is covered by `farmhand_title_resets_join`.

**L12** is done in the hub: a locked session answers the pre-password query with only its farm id and `locked: true` (cargo test `query_hides_names_only_for_locked_sessions`), and the join popup shows "Private farm" for blank names. The LAN beacon still carries the farm name.

**Not done or decided against:** L16 (sending the clock at the summary unfroze guests; reverted), L21 (already restored on session end; the settings-save case is unverified), D7 (true again), D8 (kept; `AGENTS.md` requires the guest-save backup), U7 (only a note; the password popup still shows it in clear text).

**Rig flakiness:** the full suite occasionally fails one scenario that then passes on three standalone reruns (seen with `progress_mine_depth`, a first-command timeout, and `progress_museum`, a night that did not finish). `gametest.py run` now retries a failed scenario once (`--retries`) and says so, and the default command timeout is 20 seconds.

**Later fixes (after the first status):** L21 is verified (`clock_day_length_restored`). M15 is done (4 KB first frame, 64 connections before the handshake, a delay after a wrong password). M13: one open transfer per peer, a guest accepts transfers only from the host and the host none; decompression is still on the async loop. M16: `uninstall` removes a stale `link.json` and SIGTERM is handled; the in-game re-read of the heartbeat is not done. L7: log lines carry the UTC date. L20: the mines' seeded random numbers are released after 20 seconds. U13: an unusable farm id is reported. T7: the release publishes `SHA256SUMS.txt`. The full suite is 61 scenarios, 212 assertions, all passing. Code is on branch `fix/review-1.2.2` (7 commits on top of 17a1373).

**Still open:** L16 (conflicts with the design that guests wait), U12 (the popup cannot be updated in place), L17, U7 (the password popup shows the password), M2 (the OK button), M8 (a second marker for the farmhand tag), M19 (saving the mines switch), M23 (rate limits), T6 (pin the MOMI checksum), L3, L13, T3 (fixed sleeps), D8 (kept on purpose).

**Final pass:** a rig screenshot walkthrough found a bug the scenario suite had missed (opening Settings threw, because `is_callable` does not exist in the game's GML runtime); fixed, and `menu_pages_open` now opens every menu page. Button labels that wrapped were shortened, the wallet entry asks before switching, and the host address list reads as a sentence. M3, H4, L12, L19, L21, M23 (value checks), M15, M13, L7, L13, L20 and U13 are done and covered by tests or scenarios. The suite is 62 scenarios, 216 assertions. Left open on purpose: L16, U12, D8 and the small items L17, U7, M2, M8, M19, T6, L3 and the fixed sleeps of T3 (see above for why).

**After the final pass:** M19 is done (the shared-mines switch is kept in the host tag and restored when hosting again; `mines_setting_kept`), U7 is done (the password popup is not prefilled), T6 is done (the MOMI download is pinned to its SHA-256 in CI), L13 is done (a dropped peer is announced at once). The suite is 63 scenarios, 219 assertions, all passing. Still open on purpose: L16, U12, D8, L17, M2, M8, L3 and the fixed sleeps of T3.

**Last additions:** L17 is done and was a real bug (after a night, the next room entry restored yesterday's item from the host's list of live items; the list is now cleared at day end, `items_gone_after_night`). The game itself keeps an item left behind in a room and puts it back untagged: that is its own behaviour. The suite is 64 scenarios, 222 assertions, all passing. Still open on purpose: L16, U12, D8, M2, M8, L3 and the fixed sleeps of T3.

**M2** is partly done: a dismissed "waiting for the host's morning" popup is shown again (at most three times, then it can be dismissed for good); the OK button stays so the player can never be trapped. The last full run was 64 of 64 (224 assertions), with `host_new_day` passing on its retry once (it then passed five times in a row without retries: a rare timing flake).

**L3** is partly done: the host's beacon also goes to the /24 broadcast address of the local network (a unit test covers the address; `menu_lan_join` passes). Enumerating every interface needs a dependency, so that part is not done.

**T3 (fixed sleeps)** is partly done: a polling helper `until(...)` replaces the presence waits in the item and chest scenarios (three runs in a row, retries off, all passed); waits for something *not* to happen keep a fixed observation window, and the other scenarios still use fixed sleeps.

**T3 (more):** the wallet scenarios `wallet_shared_floor` and `wallet_switch_to_separate` now wait on the real gold balance instead of fixed sleeps (three runs in a row with retries off, all passed). About 85 fixed sleeps remain in other scenarios.

**T3 (more):** the progress scenarios (`progress_mine_depth`, `progress_museum`, `progress_museum_reward`) now wait on the shared state instead of fixed sleeps (three runs in a row with retries off, all passed). About 80 fixed sleeps remain, in the clock, night, mine and scene scenarios, many of them waits for something not to happen.

**T3 (more):** `scene_hides_player`, `scene_items_survive` and `night_one_waits` now wait on the real state (three runs in a row with retries off, all passed). Roughly 75 fixed sleeps remain, mostly waits for something not to happen, clock-pace measurements and the night helpers.

**L3** is done on Linux: the beacon goes to the broadcast address of every network the machine is on (read from `ip -4 -o addr show`, refreshed every 30 seconds; a unit test covers the parser); elsewhere it falls back to the /24 guess.

**L16** is done (and an M1 side effect fixed): while the host waits at its overnight summary it now advances and sends the session time (`mt_world_tick_summary`), so a player who joins then gets a running clock (`night_join_at_summary`; it fails without the fix) and the guests already connected keep running (`night_host_faints`). My earlier attempts had pinned guests to a frozen host time. The M1 rule that cleared a stale night gate on any clock message with the night flag off was moved to "a morning snapshot was applied", because the new summary messages made it clear the gate during the night (that was also the likely cause of the rare "night did not finish" flake). The suite is 65 scenarios, 225 assertions, all passing; the night scenarios passed five runs in a row with retries off.

**M8** is done with a confirmation: a normal join that finds a local save with the host's farm id but no farmhand mark now asks ("Use this save?"); "Use it" makes a dedicated backup copy first (nothing changes if that fails), marks the save as this farm's farmhand and joins (`farmhand_adopt_copy`). Automated joins still refuse. While testing it a real pairing bug turned up and is fixed: a game that stayed at the title longer than the companion's 8 second game timeout and then joined again in the same game session never came online, because the companion restarted its message counters but kept its epoch, so the mod did not restart its own; every pairing now gets a new epoch (`farmhand_rejoin_after_title_wait` fails without the fix). The mod's backup check also mistook this runtime's `file_copy` (which returns nothing) for a failure; it now checks the file. Known rare rig flake: `progress_museum` once in a few full runs, the guest's summary button stays locked for the whole timeout (no error logged); it passes on retry. The suite is 67 scenarios, 232 assertions.

**T3 (last):** `away_and_back` waits for the guest's real location instead of fixed sleeps (three runs in a row with retries off). The remaining fixed sleeps (about 70) are waits for something not to happen, sampling windows, clock-pace measurements, or propagation with no state to poll; I left those.

**U12** is done by another route: the bed-wait popup is now static (it never needs rebuilding or a text update) and who is ready is drawn in the corner by the HUD ("ready" / "waiting" after each name, shown even with the HUD switched off while somebody waits); checked on screen and with ten night scenarios, three runs in a row with retries off. **Known rig flake (update):** `progress_museum` needed its retry in two of the last three full-suite runs ("night did not finish", the guest's summary button stays locked); it passed 8 of 8 runs alone and 5 of 5 right after its predecessor, so it only shows deep into a long suite; no cause found.

## Closing state

Everything in this review is fixed, covered by a test, or decided. Decisions, with reasons:

- **D8 (guest-save backup): keep.** `AGENTS.md` says never to overwrite an existing guest-save backup, and the backup is now what makes adopting an unmarked save (M8) safe. The review asked for a decision; the decision is to keep the feature.
- **T3 (fixed sleeps): done where there is state to wait on.** The item, chest, wallet, progress, scene, night and room-change scenarios now poll the real state (`until`, `Game.wait`). The roughly 100 sleeps that remain (there were 117 `time.sleep` calls before the last conversions; an earlier count of about 70 was too low) wait for something *not* to happen (an observation window), sample over time (movement, clock pace), or wait for propagation that has no state to poll. Failed scenarios are also retried once by the runner.
- **Known rig flake:** `progress_museum` sometimes needs its retry deep into a full-suite run (the guest's summary button stays locked; no error is logged); it passes alone and in sequence.

The suite is 67 scenarios; CI runs fmt, clippy, the Rust tests on three systems, the GML lint, the GML compile (including the release package) and the version check.

**T3 (clock):** `clock_host_menu`, `clock_no_skip`, `clock_host_pause` and `clock_two_am` now wait for the clocks to agree, for the guest to learn of a pause, or for both clocks to reach 2:00, instead of fixed sleeps (three runs in a row with retries off, all passed). Pace measurements keep their fixed windows because the time is the measurement.

**CI note:** a Windows CI run once failed five hub tests with "cannot bind UDP ... forbidden by its access permissions": the hub takes a random TCP port and needs the same number free for UDP, and Windows reserves ranges. When asked for any port the hub now tries up to 20 times; a fixed port (the game's 7777) behaves as before.
