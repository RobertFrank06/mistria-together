# Mistria Together: hand-off for the next session (after the 1.6.1 review)

Latest review: 2026-12-07 to 2026-12-08 on `main` (1.6.1, tagged `v1.6.1` on 2026-12-09): "Fourth review"
below, findings X1-X62 (X22, X39, X55 and X57 are High; X30, X33, X54, X58, X59 and X62 Medium-High). Older sections follow, newest first.

**Next (2026-12-09): the mechanics audit.** [docs/MECHANICS.md](docs/MECHANICS.md) goes through every
system of the game and marks what is tested, untested or a gap. Its "What to do next" list is the work
order; start with the Saturday Market and the dragon shrine for a farmhand (scenes the farmhand never saw).

The first review (1.2.2, commit `15173ba`) and the fix pass that followed are
summarised in "Status of the 1.2.2 review" below. That review's long status log has been
replaced by this document. Everything here is either **new** or **still open**.

## How to work from this file

- Follow "Suggested order of work" at the end. One finding is one commit (or a few), and the commit message names the finding (`N4: ...`).
- Scenario first: write the test named in the finding, see it fail for the expected reason, then fix, then run the affected tag or quick tier. Run the full suite before a release.
- Rules belong in `DESIGN.md`, facts about the game in `AGENTS.md`, work here.
- When a finding is done, mark it **done** in place and write one line saying what verified it (scenario name, test, or "code only"). Do not append a running status log; the last review's log had to be thrown away.

---

## Fourth review: 1.6.1 (2026-12-07, `main` at `41d764a`)

A review of everything after the 1.6.1 fixes landed on `main`: the GML mod,
the companion, the installer, the tools, CI and packaging, looking for
problems and for things that could be faster. **Nothing was fixed.** The
findings are X1 to X62. Four are High (X22, shipping income and the night save lost on a reconnect; X39, with three players the reconnecting guest is stuck at its summary; X55, a building a guest finishes is lost for the whole farm; X57, every remote change to a chest or the bin duplicates its old contents); Medium-High are X30 (a guest's shipping share lost when the wallet becomes shared), X33 (gold spent offline comes back), X54 (a guest removing a building duplicates it and its contents), X58 (stale chests feed a guest's crafting) X59 (crafting from a chest in another room is not shared) and X62 (two coops of one kind: a chest change in one empties it on a player standing in the other); Medium are X1, X16, X23, X24, X27, X36, X40, X41, X46, X47, X56, X61; the rest are Low or
optimizations.

### Results

| Check | Result |
| --- | --- |
| `tools/check.sh versions gml rust package` | pass: 49 cargo tests (25 unit, 6 cli, 1 lock, 9 refusals, 8 session), fmt, clippy, lint, GML compiles (source and package), versions agree at 1.6.1 |
| `cargo build --release --locked` | pass |
| Full rig suite, `gametest.py run --jobs 1 --retries 0` | **94 of 94 passed on the first attempt**, 0 skipped, 408 assertions, 2208 s (37 min). Slowest: `night_join_during` 64 s, `world_apply_throws` 61 s, `night_join_at_summary` 60 s |
| Full rig suite again, 2026-12-08, `gametest.py run --jobs 1` (default retries) | **94 of 94 passed**, 0 skipped, 408 assertions ok; `tick_isolation` failed its first attempt ("the clock step did throw on the host") and passed on retry, the X53 log race again; 2215 s. Slowest: `night_join_during` 67 s, `live_conflict` 65 s, `night_join_at_summary` 63 s |

### Fix pass (2026-12-08, `main` after `41d764a`)

Fixed, each with the scenario that fails before and passes after (the full
`sync`, `items`, `night` and `wallet` tags passed afterwards, 38 of 38 on the
tag run, plus the new ones below):

- **X57 done**: `chest_update_no_drop` (a storage node is emptied before the game's erase; the bin both ways).
- **X58 done**: `storage_not_stale` (a snapshot takes the replaced grids' chests and machines out of `STORAGE_NODES` and `FACTORIES`; the forage-position half is done too: `forage_lists_not_growing`, the snapshot apply empties `FORAGEABLES.candidate_positions` and `ARCHAEOLOGY.dig_sites_per_room` first; without it the guest's forage list was 358 after joining (double) and 537 after a rejoin, with it 179 both times).
- **X55 stopgap**: a guest's "Build" on a construction site is refused with a toast (code only; the real fix, sending the finished building, is open).
- **X55 routed to the host (2026-12-08)**: a guest's Build on a complete site sends `bq`; the host re-checks the site and recipe and runs the game's own steps (drain, `remove_blueprint_from_location`, `write_node` of `building_on_finish`; no effects, default name). The site's `wd` reaches guests at once. When the host's scan sees a building where synced objects stood (a finished site, also the host's own Build or a moved building), every guest gets a fresh snapshot a second later (`send_all_at`), so the building and its interior arrive the same day. Scenario `building_guest_build` (the same-day step failed before).
- **X54 host half done (2026-12-08)**: the host's building removal is now sent (`wd`; buildings are removal-synced only: `mt_sync_object_removal_synced`), a guest erases the building at once, and the host ignores a building `wd` from a guest. Before, the guest kept the building and its full chests until the morning while the drained contents lay outside. Scenario `building_host_remove` (dev command `building_remove`) passes, and times out with the send turned off.
- **X22 done**: `night_drop_at_summary` (an announced night stays announced when the last guest leaves; a returning player gets its share back under its new id).
- **X39 done in code**: the host sends the announcement again to a player that reports held for a night already announced ; scenario `night_drop_three_players` (3 players, `night`) passes, and fails with the resend turned off (guest 1 stays at its summary).
- **X23 done**: `items_host_away` (the host restores by the grid in the guest's request).
- **X30 done**: `money_switch_at_night` (the planned shares of the farmhands online join the pool at the switch; a guest in shared mode no longer pays itself again).
- **X33 done in separate mode**: `money_offline_spend` (the guest keeps gold spent or earned while offline unless a wallet switch changed its ledger balance) and `night_drop_at_summary` (a late ledger answer no longer overwrites a share the guest was paid first). The shared wallet's offline changes are still open.
- **X33 shared half done (2026-12-08)**: a guest remembers whether its session ended in shared mode and its gold then; on the first `gm` of the next session it sends the difference as an ordinary `gd` once the pool is applied (`mt_money_on_mode`, `mt_money_reset`), so the X60 debt rule covers a spend the pool cannot pay. Scenario `money_offline_spend_shared` passes and shows 1400 instead of 1350 with the send turned off. Limit: the baseline is in memory, so a guest that restarts its game offline still loses the change.
- **X35 done**: `progress_museum_offline` (a guest sends its whole museum list once the world is adopted).
- **X27 done for the menu**: `chest_closed_on_drop` (an open chest closes with the session); the unbounded wait for a closed chest before adopting a snapshot is open.
- **X56 done**: `live_place_refused` (a refused placement is retried every second for 30 s).
- **X3 done (code only)**: resent soil cells go in batches and the grid reference is stringified once per message.
- **X9, X10, X14, X17 done (code only)**: CI and release run `cargo test --workspace --all-features`; `COVERS` lists the missing files and drops the tag `money`; `mt_dev_reset` clears `dev_lan`, `pending_join`, `pending_friend_addr`; the client drops a game message too large for a frame instead of letting the hub end the session.
- **X59 done**: `chest_change_far_room` (the storage sweep also watches chests that stand in other rooms; their signatures live in `far_sigs`, apart from the current room's).
- **X11, X19, X20 done (code only)**: `sent_at` is cleared on leave; `spike_title_button` writes into the rig's folder; `check-gml.sh` takes the newest checker and says which.
- **X2 done (code only, not timed)**: `mt_items_all` and `mt_items_find` use `with (obj_item)`; the `items` tag passed (13 of 13).
- **X16 done**: `live_changes` now also compares the whole grid (the sweep finds the far removals; no bug found).
- **X21 done**: `DESIGN.md` section 10 matches the screens.
- **X61 done**: `live_rugs` (the rug layer is scanned and sent as `wo`/`wd` with `r: 1`; the digest lists rugs; both players' paths survive a night).
- **X28, bounded wait**: a chest left open no longer holds a snapshot back for ever (closed after 1800 frames; code only; the "hold the farmhand until the first snapshot" half is open).
- **X53 done (code only)**: `tick_isolation` and `tick_isolation_entry` wait for the log line before checking it (not run again yet).
- **X28 hold done (2026-12-08)**: world sends were already gated on `adopted`; now `mt_sync_holds_player` also vetoes `object.interact` for a guest whose first snapshot is not applied, for at most 1800 frames, with a toast. Scenario `farmhand_held_until_snapshot` passes, and fails with the hold turned off (objects usable before the snapshot). Tool use is held too: the `tool.targets` filter (`mt_sync_filter_tool_targets`) returns no cells while the farmhand is held; the scenario checks it with the dev command `tool_targets` (failed with count 1 before the filter).
- **X31 done (code only)**: the hub holds at most 8 unidentified connections per remote address (loopback exempt); README warns about short passwords on an open host port. **X32, X34, X12 done** (the `menu`, `mines` and `smoke` tags passed, 17 of 17): a locked session's LAN beacon carries no names (the Join row says "Private farm"); the host draws the mine seed when it makes the day's itinerary; README says what a host crash costs a farmhand.
- **X46 done for adoption and sale**: `animal_menu_guest` (the adoption and sell menus close on a guest with a toast; moving an animal is shared since the live daycare change: `dc` carries any change of building, scenario `animal_move_guest`, which times out with the `dc` send turned off).
- **X62 partly done (code only)**: a change for a twin interior (same location id as the room the player stands in) waits in the retry list (up to 1800 ticks) until the player has left, so no phantom is drawn and the erase cannot throw; scenario `coop_twin_chest` (2026-12-08): the host builds two small coops, the guest stands in coop A while the host changes a chest in coop B and places a new one there; the guest keeps B's old contents and draws nothing while in A, and has B's new state once it leaves. With the guard turned off the new chest is drawn in coop A (`drawn: true`) and the scenario fails. The chest-emptying half (b) no longer shows even without the guard: a chest update no longer erases first (X57).
- **Full suite after all of the above except X46 and the last X62/retry guard**: `gametest.py run --jobs 1`, **105 of 105 passed**, 444 assertions, no retry needed.
- **X47, snapshot half done**: `sync_upper_floor` (the snapshot carries `DECOR.upper_floor`). The purchase half: a guest's Ryis ledger has every option but the shop locked (`instance.created` on `obj_ryis_store`; scenario `ryis_guest_locked` makes a ledger instance with a dev command: the guest's options are [open, locked, locked], the host's all open). Note for later work: `is_bool` does not exist in this runtime and `check-gml` does not catch an unknown function; the snapshot apply failed at run time.
- **X37, X42 done (code only)**: a chest request that gets no answer for 10 s is dropped with a toast, and an answer for another chest is ignored (a late grant is handed back); a reset while waiting in bed says so. The chest and night scenarios pass.
- **X38 (d), X29, X15 done**: the mid-day snapshot toast says "Caught up with ..."; `game.json` keeps the last name and farm between scenes; the bug report writes the home folder as `~` (unit test `the_home_folder_is_not_named`). The `farmhand`, `menu` and `sync` tags passed 46 of 46; `ipc_write_failures` failed its first attempt once ("the guest drops the broken session", 20 s) and then passed on retry and three more runs in a row: a warm-start flake, not investigated.
- **X49 done**: README names the host-only Build, the removal gap and the state that is not live yet.

Not touched: X62, X59, X61, and the rest below.

- Full suite after X36–X52: 112/112 (one retry). `night_guest_acts_early` failed once on a `near` compare: forage grass and weeds stood in different rows on the two machines, which looked like the forage-position half of X58. That half is now fixed; `night_guest_acts_early` then passed 3 of 3 (it failed about once in four full runs before, so this does not prove the link).

- `ipc_write_failures` flake: the guest restarts its session after 60 failed batch writes, and a write is only tried while something is queued, so an idle guest (little pose traffic) can need much longer than the scenario's old 20 s. The wait is now 90 s. This is the likely cause, not proven: the runs where it failed were not logged at frame level.

### After the release (2026-12-09, `v1.6.1` tagged)

- The Windows CI job failed on the tag's `main` push: `refusals` tests could
  not bind UDP (os error 10013). Windows hands out TCP ports in order and
  reserves whole UDP ranges, so the hub's 20 TCP-first retries for port 0 all
  landed in one reserved range. Fixed after the tag: with port 0 the hub binds
  UDP first and puts TCP on the same number (`hub.rs`); CI passes on all three
  systems. A fixed port was never affected, so the published 1.6.1 is fine.
- Read again: the shared daycare (X43) and the guest's Build (X55). Two Low
  findings, not fixed (each needs a new message, so a wire change):
  - **Y1 (Low). Done (1.6.2, `MT_PROTO` 15): the host answers a refusal with `bn` and the guest shows a toast; scenario `building_guest_build_refused` (failed before, timing out on the answer).** A refused `bq` was silent: the host returns a reason from
    `mt_progress_host_build` (materials missing, no site, out of range) but
    tells nobody, and the guest's toast already said "Asked the host to build
    it". **Fix:** the host answers a refusal with a short message the guest
    shows as a toast.
  - **Y2 (Low). Done (1.6.2): a guest's `dc` goes to the host with `f` (where the animal was); the host applies it only from there and if it fits, passes it on, or answers the mover with where the animal is; scenario `animal_move_race` (holds the host's progress messages with `hold_progress` so the moves cross; failed before with host 1, guest -1).** Two players moving the same animal out of the daycare at the
    same moment into different buildings end up with it in each other's
    building, until the next morning's snapshot. A `dc` into a full building
    is dropped the same way. The game itself never moves an animal from one
    building to another, so this only follows such a race. **Fix:** let the
    host decide moves (a guest's `dc` goes to the host, which applies and
    sends it on, or answers with where the animal is).
- **Y3 (Low, from the pre-release read). Done (1.6.2, no wire change): nothing on screen said how to reach the Multiplayer panel. The first time a game is online and free to play, a toast names the key (`mt_ui_tick_key_hint`); toasts are now logged (`toast: ...`). Scenario `menu_key_hint` (failed before, timing out on the notice).**
- Shuffled full run after Y1, Y2 (`--shuffle 4242`, no retries): 128 of 130.
  `bug_report` had no mod log after a warm reset: the reset deletes
  `mod_data`, and the game keeps writing its log to the deleted file. Waiting
  for the file did not help (the next shuffled run, 130 of 131, timed out on
  it); the scenario now has `FRESH = True`. `progress_museum` again (the guest's
  night did not finish). **Found and fixed (rig only):** a donation that
  happens to bring a renown level-up shows the game's reward popup in the
  middle of the summary's sequence, which waits for the player to tap it
  (`RenownSequenceMenu.gml` `level_up_continue_check`); nobody did. Reproduced
  once in three after `chest_closed_on_drop`; `summary_next` now closes that
  popup, and scenario `night_renown_level_up` (dev command `renown_gold`)
  forces a level-up: it failed the same way without the change and passes with
  it. The night dev state reports `eod_renown`, `eod_popup`, `eod_popup_text`
  and `eod_scene`.
- **N10, full chests measured** (throwaway probe, removed): 150 full chests
  (36 stacks each, 5400 stacks) on a new farm raise the world snapshot from
  755 KB raw / 73 KB packed to 1798 KB / 116 KB; the host builds it in 0.6 s
  either way, the guest applies it in 0.7 to 1.6 s instead of 0.6 s. Far
  under the 64 MB limit; nothing to do.
- Full suite after Y1 and Y2 (1.6.2, `MT_PROTO` 15): **129 of 129**, 549
  assertions, no retry needed.

### Read this time

In full: `MtSync`, `MtPlayers`, `MtIpc`, `MtBoot`, `MtNet`, `MtWorld`,
`MtItems`, `MtNight`, `MtFarm`, `MtMoney`, `MtUi`, the tick of `MtProgress`;
`bridge.rs` (run loop, scan, batches), `client.rs` (session loop), the
autostart part of `install.rs`, `blob::send`, both workflows,
`package-mod.sh`, the packaging scripts and the runner's `COVERS` table. Checked
against the game: `StoreMenu.gml` (purchase order, for X1). In a second
pass, also in full: `hub.rs`, `lan.rs`, `report.rs` (writer and sanitizing),
the frame decoding of `proto.rs`, `main.rs`, `MtScreen`, `MtMenu`, `MtMines`,
all of `MtDev`, the release stub, `rig.sh`, the runner's helpers, and in a
third pass `lib.rs`, `paths.rs`, the rest of `install.rs`, `lan.rs`,
`report.rs` and `proto.rs`, all of `MtProgress`, and every scenario file
(including the `_night`, `_clock`, `_mines` and `_wallet` helpers); in a
fourth pass the session setup of `client.rs` (lines 1-440: run loop, retry,
query, resolve, handshake), the types of `bridge.rs` (1-160), all of
`blob.rs`, `gametest.py`, `lint-gml.py`, `check-gml.sh`, `check-versions.sh`
and `check.sh`; then README, DESIGN, READ-ME-FIRST, the manifests and the four companion test files. With that every file in the repository has been read (the UI screenshots in `docs/ui` excepted).
One throwaway rig probe (for X16) was run and removed. The later passes found
one Medium, a test gap (X16); the rest is Low (X13-X15, X17-X21).

### Findings

| # | Severity | Problem |
| --- | --- | --- |
| X1 | **Done (X1a: the guest lowers its mirror at once, a refusal resends the true balance; scenario `wallet_shared_refused_spend`; the free-goods half: a refused spend is a debt taken from that player's next earnings)** | Shared wallet: a guest gets what it buys before the host has checked the balance; a refused spend (`gx`) leaves the guest with the goods for free |
| X2 | Low (perf) | Dropped items: every frame walks every `obj_item` and builds a fresh array; `mt_items_find` does that again per lookup |
| X3 | Low (perf) | A snapshot's resend (`wa`) sends one `wt` message per soil cell; the host builds a JSON key per cell for every soil change |
| X4 | Low (perf) | The signature scan serializes every object within 12 cells to JSON every 40 frames, and a changed one is serialized twice |
| X5 | Low (perf) | The IPC: while paired the bridge tries to open the next batch file every 3 ms, and the game writes a new batch file about 20 times a second |
| X6 | **Closed, measured (2026-12-09): a snapshot is 73 KB packed on a new farm and 116 KB with 150 full chests, two 60 KB chunks; the wait is one or two frames' worth of data, not 256 chunks** | Reliable messages wait behind a whole file transfer in the client's single write queue (up to 256 × 60 KB) |
| X7 | Low | Items announced by any player are stored by the host and replayed to others without checks |
| X8 | Low | `install` and `uninstall` stop every running companion daemon of the user, `--instance` ones too |
| X9 | Low | CI: `cargo test` without `--workspace --all-features`; actions and toolchain unpinned, so a new clippy lint can fail the release job at tag time |
| X10 | Low (tools) | `gametest.py --changed` maps no tag for `main.rs`, `lib.rs`, `proto.rs`, `install.rs`, `paths.rs` or `MtDev.gml`; `COVERS` names a tag `money` that no scenario has |
| X11 | Low (tidiness) | Small leftovers (see details) |
| X12 | Idea | A guest loses its whole day when the host's game crashes; worth a design note |
| X13 | Low | The hub redirects a player's UDP traffic to whatever address sends a datagram with that player's token |
| X14 | Low (tools) | `mt_dev_reset` misses `dev_lan`, `pending_join`, `pending_friend_addr`; `AGENTS.md` says it clears everything |
| X15 | Low (privacy) | The bug report names the data folders (the home folder, often the user name) and keeps nearby hosts' names |
| X16 | **Medium (tests)** | `live_changes` (quick tier), `away_and_back` and `bad_network` remove objects that their world check never looks at: removals far from the player (the sweep) are not verified anywhere |
| X17 | Low | A game message over 2 MB is sent as a frame the hub refuses, which ends that connection (the host's: the whole session) |
| X18 | **Done: a folder found after start is locked before it is watched (`lock_dir`; unit test `a_folder_has_one_companion_and_a_missing_one_is_skipped`)** | The companion locks only the exchange folders that exist when it starts; one created later can be served by two companions |
| X19 | Low (tools) | Small test-side leftovers (see details) |
| X20 | Low (tools) | `check-gml.sh` takes whichever MOMI checker `find` lists first; `lint-gml.py` counts `t: "x"` in comments as sent |
| X21 | Low (docs) | `DESIGN.md` section 10 promises a host name on Join rows and "last played" on Host rows; the screens show neither |

#### Details

- **X1 (Medium, from reading; not reproduced; a known gap).** The README lists
  the end result under "What does not (yet)": "a purchase the host's balance
  cannot cover is refused with a message, but the item is already in the
  buyer's inventory". It is kept here because it breaks `DESIGN.md` section 6
  ("nobody can spend below zero", "the same item is never paid for twice"),
  and because the one-player case below is cheap to close. In shared mode a guest's
  `player.gold_delta` filter sends `gd` and returns 0
  ([MtMoney.gml:93](mod/mt/gml/MtMoney.gml:93)): the guest's own gold does not
  move until the host's `gb` comes back. The game hands over the goods
  **before** it takes the money (`StoreMenu.gml` gives the basket, then calls
  `ARI.modify_gold(-basket_total)`; the same order in Ryis' upgrades, the
  bathhouse, the wishing well, adoption). The host checks the balance only when
  `gd` arrives ([MtMoney.gml:317](mod/mt/gml/MtMoney.gml:317)) and answers a
  refusal with `gx`, which only shows a toast. So:
  - two players spend the same last gold at about the same time: both local
    checks pass (each still sees the old balance), the host takes the first,
    refuses the second, and the second player **keeps the goods for free**;
  - one guest buying twice within one round trip (a slow connection, two
    shops in a row) passes the second check against the unchanged balance,
    with the same result.

  **Fix (choose):** (a) the guest lowers its local mirror at once (let the
  delta through locally, still send `gd`) and the host's `gb` corrects it, so
  the next local check already sees the spend; a refused `gd` then at least
  shows the right balance afterwards. (b) In addition, on `gx` take the amount
  back as debt: the host records it and takes it from the next income. (a)
  closes the one-player case; the two-player race needs (b) or a host-side
  reservation. **Test first:** a `wallet` scenario with two guests at 100 g
  shared, both buying a 100 g item in the same frame (dev command that calls
  `ARI.modify_gold(-100)` and gives an item): today one gets the item without
  paying.
- **X2 (perf).** `mt_items_scan_pickups` runs every frame while others are
  online and calls `mt_items_all()`, which walks `instance_find(obj_item, i)`
  into a new array with a `try` per instance
  ([MtItems.gml:47](mod/mt/gml/MtItems.gml:47), [:165](mod/mt/gml/MtItems.gml:165)).
  `mt_items_find` builds that array again for each lookup, so
  `mt_items_restore` is (live items × instances). On a farm with many loose
  stacks (clearing debris together) this is per-frame garbage. **Fix:** `with
  (obj_item)` in place of the array; keep a `gid -> instance` map refreshed in
  the scan and look up from it. Measure with the dev overlay before and after.
- **X3 (perf).** `mt_sync_resend` ([MtSync.gml:945](mod/mt/gml/MtSync.gml:945))
  sends every remembered soil cell as its own `wt` message. After a morning
  where players watered a few hundred blocks, a guest that applies a snapshot
  gets a few hundred messages in one batch. And `mt_sync_cell_key` calls
  `json_stringify(g)` per cell ([:927](mod/mt/gml/MtSync.gml:927)), in
  `mt_sync_remember` and in `mt_sync_host_receive` for every cell of every
  batch. **Fix:** group resent cells per grid into `wt` batches of
  `MT_SYNC_TERRAIN_BATCH`; stringify the grid ref once per message.
- **X4 (perf; second serialization removed in the fix pass, the 25x25 scan every 40 frames stays; sync tag 23/23; measured 2026-12-08 on the rig, two players, 2.5k objects: `sync.scan_us` (smoothed over every sync tick) averaged 770 µs with no chests and 803 µs with 6 chests of 36 stacks each, about 0.2 ms per full chest on the one frame in 40 that scans, so 30 full chests would cost about 7 ms in that frame; not worth spreading out).** `mt_sync_scan_signatures` ([MtSync.gml:716](mod/mt/gml/MtSync.gml:716))
  runs `json_stringify(mt_sync_object_data(...))` for every object in the
  25×25 area every 40 frames, so a room full of chests (inventories) costs
  real time in one frame. When one differs, `mt_sync_emit_object`
  serializes it again. **Fix:** let `mt_sync_emit_object` take the data
  already built, and spread the area over several frames like the sweep.
  Check `sync.scan_us` in the rig (a farm with 30 full chests) before
  deciding whether it matters.
- **X5 (perf, measure on Windows first; on Linux measured 2026-12-08: each rig companion used about 1% of one core over 20 s of an idle two-player session, so it is not worth doing for Linux).** The bridge loop sleeps 3 ms while
  paired and each turn tries to `fs::read` the next `g_` batch
  ([bridge.rs:353](companion/src/bridge.rs:353), [:533](companion/src/bridge.rs:533)):
  about 330 failed opens a second. The game writes a batch file whenever its
  outbox is not empty, which with poses every 3 frames is about 20
  create/rename/delete cycles a second, plus `link.json` 4 times a second.
  Cheap on Linux; on Windows with an antivirus scanning each new file it may
  show up as CPU or hitches. Nobody has measured it (N6 is still open). **Do:**
  ask a Windows player for the companion's CPU use while playing; if it
  matters, back off to 8 ms when the last few reads found nothing.
- **X6** (closed 2026-12-09 with the N10 chest measurement: real snapshots are about two chunks, so the queue never holds more than that ahead of a game message on a normal link; looked at in the fix pass, left: a second queue lets game messages overtake the chunks of the snapshot they follow, which the host's `wa` resend would have to repair; only worth it for very large worlds on slow links). The client's writer task takes all TCP frames from one bounded
  queue of 256 ([client.rs:513](companion/src/client.rs:513)), and
  `blob::send` fills it with 60 KB chunks. A reliable message queued after a
  transfer waits for the whole transfer: up to 15 MB, about 90 s at the
  170 KB/s of `bad_network`. Poses go by UDP and do not wait. Today's
  snapshots are about 100 KB packed (N10), so this only matters for very
  large worlds on slow links. **Fix if needed:** a second, priority queue for
  game messages that the writer drains first.
- **X7** (part done 2026-12-08: an `id` whose fields or items this game cannot read is dropped before the host stores it, so one broken announcement is no longer replayed to everybody entering the room all day; scenario `items_bad_announce`, which failed with all 3 broken ones stored before. Valid but invented items are still trusted, as below.) A host stores every `id` it gets in `meta`/`live` and replays it
  to anyone entering that room ([MtItems.gml:121](mod/mt/gml/MtItems.gml:121));
  the items inside are deserialized as sent. Players are trusted and the
  lists are cleared every morning, so this is noted only: one modified or
  buggy client can create items for others, the same class as R6/V11.
- **X8** (fixed on Linux, 2026-12-08: without systemd `install` scans `/proc/*/cmdline` and stops only daemons with neither `--instance` nor `--data-dir`, never itself; `install::is_plain_daemon_argv`, unit test `daemon_argv_filter_skips_instances`. Windows still uses `taskkill /IM`, on purpose: `install` must stop whatever runs the installed exe, because Windows locks a running file and the copy would fail; the rig is Linux-only and players run one companion, so a PowerShell command-line filter would only add an untestable failure path. The Windows target compile-checks (`cargo check --target x86_64-pc-windows-gnu`).) On Linux without systemd `install` runs
  `pkill -f "[m]istria-together daemon"`, and on Windows `taskkill /IM
  mistria-together.exe` ([install.rs:258](companion/src/install.rs:258),
  [:286](companion/src/install.rs:286), [:329](companion/src/install.rs:329)).
  Both stop every daemon of the user, including `--instance` ones and the
  rig's. Players do not run several, so code only; narrow the match to
  daemons started without `--instance` if it ever matters.
- **X9** (toolchain half done: `rust-toolchain.toml` pins 1.100.1 with clippy and rustfmt; bump it on purpose). `ci.yml` runs `cargo test --locked`, `AGENTS.md` says `cargo test
  --workspace --all-features --locked`. The release job uses
  `dtolnay/rust-toolchain@stable` and actions by tag, not by SHA: a new
  stable clippy lint (`-D warnings`) can fail a release after the tag is
  pushed. **Fix:** same test command in both; pin the toolchain version in
  `rust-toolchain.toml` (bump it on purpose); optionally pin actions by SHA.
- **X10.** `COVERS` in [gametest.py:145](tools/gametest.py:145) has no entry
  for `main.rs`, `lib.rs`, `proto.rs`, `install.rs`, `paths.rs` or `MtDev.gml`,
  so `run --changed` after editing them runs only the quick tier. `proto.rs`
  and `lib.rs` change every session. Also `"money"` is listed for
  `MtMoney.gml`, but no scenario has that tag (it is `wallet`). **Fix:** map
  `proto.rs`/`lib.rs` to `sync`, `farmhand`; `main.rs`/`install.rs`/`paths.rs`
  to `menu`, `smoke`; drop `money`.
- **X11 (tidiness).** `sync.sent_at` (host: frame each peer was last sent a
  snapshot) keeps departed peers' numbers
  ([MtSync.gml:1027](mod/mt/gml/MtSync.gml:1027)). The hub counts numbers
  upwards and only reuses one after 253 joins, so this is only tidiness:
  clear the entry on `leave`.
  `mt_ghost_draw` looks the peer up twice. The client's unpacker keeps the
  path of every file it ever wrote until the session ends (one per morning).
- **X12 (idea, not a bug).** A farmhand's save is only written after the host's world
  has been adopted, and the session's end drops `adopted`, so when the
  host's game crashes at 5 pm the guest loses everything since its last
  save (that morning): items gathered, skills, relationships. That is by
  design (`DESIGN.md` section 2: a farmhand is only played while joined, and
  the save holds the whole world). Worth a sentence in the README ("if the
  host's game closes, your day since the morning is not kept") and a
  decision in `DESIGN.md` whether a guest should be allowed one save of its
  own world when the session ends after it had adopted the host's world that
  day.
- **X13.** `udp_loop` sets `peer.udp_addr` from any datagram whose token
  matches ([hub.rs:266](companion/src/hub.rs:266)). The token travels in
  clear in `Welcome`, so anyone who can read a player's TCP stream can send
  one datagram and receive that player's poses from then on (the player's own
  hellos move it back within a second). The protocol is plain text anyway
  (passwords too, documented), so this adds little. Note only; if the
  protocol is ever encrypted, bind the token to the TCP peer's IP.
- **X14.** `mt_dev_reset` ([MtDev.gml:123](mod/mt/gml/MtDev.gml:123)) does not
  clear `dev_lan` (set by `fake_lan`), `pending_join`, `pending_friend_addr`
  or `report_gen`. `AGENTS.md` says it "clears every `global.__mt` field that
  is assigned anywhere" apart from two. Today `menu_lan_join` clears its fake
  list itself, so nothing leaks, but a scenario that stops early with a pass
  would leave the next scenario's Join tab faked. **Fix:** add them to the
  list, and name the fields that stay on purpose (`bound_keys`,
  `control_seq`, `run`, `ui_page_seq`, `default_port`, `hotkey_registered`)
  in `AGENTS.md`.
- **X15.** `report::write` puts "game data folders: <path>" into `info.txt`,
  and on Linux, macOS and Windows that path holds the user name. The copied
  `link.json` masks `lan[].addr` but keeps each nearby host's player and farm
  name. The notice says only addresses are in the logs. **Fix:** write the
  folders with the home folder replaced by `~`; drop or mask `lan[].name`
  and `lan[].farm`. Extend `report::tests::addresses_are_masked`.

- **X16 (Medium for the tests; confirmed).** The dev command `find` lists the
  first twelve objects in grid order, from cell (0,0). `live_changes`,
  `away_and_back` and `bad_network` erase `objs[0]` (and `objs[1]`) and then
  call `expect_same_world(..., "near")`, which compares only 14 cells around
  the player at (100,100). A throwaway probe on a new farm printed `find` =
  (124,0), (132,0), (124,2) ... (132,10), all far outside that window. So the
  three scenarios pass whether those removals reach the other game or not.
  `live_changes` is in the quick tier and is the main check for live changes;
  its docstring says "near the start". Near-the-player removals are covered
  by `live_during_snapshot`, `live_change_next_to_remote` and `live_conflict`,
  but a change **far** from the player, the kind only the background sweep
  (`MT_SYNC_SWEEP_CELLS`) finds, is checked by no scenario. **Fix:** let
  `find` take the player's position and a radius (or use the `digest` objects
  as `live_during_snapshot` does) and pick near objects for the near check;
  add one check with `expect_same_world(..., "grid")` or a direct `present()`
  for an object far from both players, to cover the sweep.
- **X17.** `MAX_FRAME` is 2 MB ([proto.rs:15](companion/src/proto.rs:15)) and
  the hub drops a connection whose frame is longer. The client wraps any game
  message in a `Relay` frame without checking its size
  ([client.rs:689](companion/src/client.rs:689)). No message today comes
  close (the largest are `wo` with a chest's inventory, a few KB), so this is
  a guard: refuse and log an oversized message in the client (or in
  `mt_ipc_flush`) instead of letting the hub end the session.
- **X18.** `lock_dirs` ([lib.rs:212](companion/src/lib.rs:212)) skips folders
  that do not exist yet, and the bridge adds folders found later
  (`rescan_dirs`) without locking them. On a fresh install the companion
  starts before the game ever made its `ipc` folder, so a second companion
  started by hand later is not refused for it. Both would then read and delete
  the game's batches. Only happens with a manual second start; lock a folder
  when it is first written to.
- **X19.** `spike_title_button.py` writes its screenshot to a fixed path in
  another session's scratchpad (`/tmp/claude-1000/...099c3dea.../title.png`):
  use `RIG / "screenshots"`. `fuzz_messages` is `MANUAL`, so no full run
  includes it; it took 2 minutes and found V11; consider running it before
  releases (`AGENTS.md` release checklist). `mt_sync_dev_state`
  ([MtDev.gml:1148](mod/mt/gml/MtDev.gml:1148)) walks every cell of the grid
  (about 57,000 on the farm) every 15 frames to count objects; in the rig that
  inflates frame times measured there, and it counts only objects that occupy
  their own top-left cell (trees do not, the T-l pitfall). `wallet_shared_floor`
  checks the gold of a raced purchase but its `spend` command gives no goods,
  so it cannot see X1.

- **X20.** `check-gml.sh` uses `find ~/.net -name momi-gml-check | head -n1`.
  This machine has one today, but each MOMI version MOMI extracts adds a
  folder, and `find` does not order them, so a local check can silently use
  an older checker than CI's pinned v0.17.0. Pick the newest by modification
  time, or print the path it uses. `lint-gml.py` reads `t: "x"` from the raw
  text, comments included, so a type mentioned in a comment counts as sent,
  and a type sent through a variable (`{ t: _t }`) is not seen. Neither has
  hidden anything yet (the message table and the handlers agree today).

- **X21.** `DESIGN.md` section 10: Join rows show "the farm name, the host,
  players online out of 8, and a lock mark"; `mt_mp_lan_label`
  ([MtScreen.gml:166](mod/mt/gml/MtScreen.gml:166)) shows the farm (or, without
  one, the host's name), the players and the lock, never both names. Host rows
  are "farm, character, date, last played"; `mt_mp_host_tab` shows farm,
  character and date. Also section 10 still says "A **Servers** section (relay)
  comes later" while the relay lives in Host settings. Either change the
  screens or the text; the companion tests (`cli.rs`, `refusals.rs`,
  `session.rs`, `lock_test.rs`) and the README were read against the code and
  agree with it.

Read and found fine in the second pass: hub admission, queue limits and
host-leave handling; LAN beacon bounds; the ZIP writer; frame length checks
before allocation; the menus' password and relay handling; the mine seeding
(seeded only between `room_build_begin` and `floor_built`, released after
20 s otherwise); the release stub defines every `mt_dev_*` the mod calls (the
package compile check proves it).

### Fifth pass: probes in the rig (2026-12-07)

Throwaway probes against the real game (a timing dev command, added, run
and reverted with `git checkout`; and two scenario scripts kept outside the
repository). The rig was reinstalled with the clean mod afterwards.

| # | Severity | Problem |
| --- | --- | --- |
| X22 | **High (confirmed)** | A guest whose connection drops during the overnight summary and comes back makes the host start the night a second time; the second plan sees an empty bin, and **the whole day's shipping income is lost for every player** |
| X23 | **Medium (confirmed)** | A guest entering a room is sent the loose items of the room **the host** stands in, not its own: with the host elsewhere it sees none of them, and an untagged copy from its own game can then be taken twice |
| X24 | Medium (perf, measured) | Loose items cost about 12 µs each per frame (2.4 ms for 200), and the host's restore after a room entry or scene is quadratic (200 items: about 0.5 s) |
| X25 | Low (perf, measured) | Sync costs on a new farm: 0.35-0.5 ms per frame, plus 1.3-1.5 ms every 40 frames (signatures) and 13 ms on each room entry (baseline); the host stalls 0.55 s per snapshot |
| X26 | **Done: `a mod b` works in the runtime (`7 mod 3` = 1, checked in the rig); `lint-gml.py` now flags `mod` only as a name** | `lint-gml.py` also flags `mod` used as the modulo operator (`a mod b`); whether this runtime accepts the operator was not checked |
| X27 | **Medium (confirmed)** | A short reconnect while a guest has a chest open frees the chest's lock on both sides while the menu stays open: a second player can open it too |
| X28 | Low-Medium (world half confirmed) | World actions a guest takes while its connection is down are undone by the next snapshot, but it keeps what they gave it (chop a tree, keep the wood, the tree comes back) |
| X29 | Low | A guest that reconnects during its summary is announced as "Player" (the game reports no name without a player object) |

- **X22 (High, confirmed in the game).** Probe: host and guest on the farm,
  10 turnips in the bin (400 g), both go to bed and wait at their summary.
  The guest's companion is restarted (a short connection loss). Its
  `control.json` still says "join", so it is back as a new player within
  seconds. Result after the night and after the rejoin: **host +0 g, guest
  +0 g**, expected 200 g each. The host's log shows "night starts" twice.
  What happens:
  1. When the guest leaves, `mt_night_on_leave` finds no other players and
     calls `mt_night_reset()` ([MtNight.gml:376](mod/mt/gml/MtNight.gml:376)),
     which clears `gate_open` although the night was already announced.
  2. Both games are still at their summary, so `mt_night_tick` holds them
     again and reports them ready. The host sees everyone ready and announces
     a second night.
  3. `mt_night_host_check` computes `mt_money_bin_total()` again
     ([MtNight.gml:205](mod/mt/gml/MtNight.gml:205)). The bin was already sold
     (and its local payout cancelled) at the first summary, so it is 0. The
     new plan replaces the first in `mt_money_on_night`, and everyone is paid
     their share of 0.

  Without the quick rejoin (the guest leaves at its summary and stays away
  for the night; confirmed in the game on 2026-12-08): the host keeps its
  first plan and pays itself 200 g; the guest, offline, pays itself its
  planned 200 g in its own morning (the plan and `cancelled` survive the
  session reset). Its end-of-night save is refused (offline, not adopted).
  On the rejoin the host's ledger (`gm`) sets its gold back to the value from
  before the night: **guest +0 g** in the end. That part is X33. Both break `DESIGN.md` section 6 ("gold
  is never created or destroyed"). **Fix:** an announced night stays
  announced until this game's own new day (`mt_night_reset` must not clear
  `gate_open`, or `mt_night_host_check` must not start a second night for
  the same `CALENDAR.time`). The plan is fixed at the first `ng`; key the
  shares by farmhand id (`fh`) rather than player number, and resend a
  reconnecting farmhand its share. A guest that pays itself the bin offline
  must report that to the ledger, or hold the payout until it is back.
  **Scenario:** keep the probe as `night_drop_at_summary` (`wallet`, `night`).
  A second run gave the same result (0 g each), and showed one more effect:
  **the guest's end-of-day save is not written.** It came back as a new
  player before its morning, `adopted` was false at its own `save_game`, and
  the save guard refused it. Its save list was empty after the night, where a
  normal night writes one (`farmhand_first_join` checks for it). A farmhand
  whose game is closed before the next night therefore loses that whole day.
  The fix above (an announced night stays announced, and a farmhand that had
  adopted the world this day may save its own night) covers both.
- **X23 (Medium, confirmed in the game).** `il` carries the guest's grid
  (`{ t: "il", g: ... }`, [MtItems.gml:395](mod/mt/gml/MtItems.gml:395)), but
  the host's handler calls `mt_items_restore(_peer.id)`
  ([:430](mod/mt/gml/MtItems.gml:430)), which compares each item with the
  host's own `GRID` ([:150](mod/mt/gml/MtItems.gml:150)). Probe 1: guest in
  its house, host drops a turnip on the farm and goes into its house, guest
  enters the farm: **the guest sees no item** (the host still has it live).
  Probe 2 (the guest had seen the item before): the guest sees one item with
  **no gid**, the copy its own game parked in `lost_items`. Nobody restores
  the tagged one, so `mt_items_drop_untagged_twins` has nothing to match. The
  guest can pick up that copy without asking, and the host can still take
  the real one: the README's "known gap" (items picked up twice) is reached
  whenever the host is not in the room. The scenarios `items_leave_return`
  and `items_no_duplicate` always keep the host on the farm. **Fix:** restore
  by the `g` in the message (`mt_items_restore(_to, _g)`); add both probes as
  scenarios (`items_host_away`).
- **X24 (measured).** With 200 loose turnips on the farm,
  `mt_items_all()` took 2.4 ms, and it runs every frame
  (`mt_items_scan_pickups`) while others are online. `mt_items_find` costs
  the same again per call, and `mt_items_restore` calls it for every live
  item of the room. That is about 0.5 s on each room entry or scene end of
  the host with 200 items, and `mt_items_drop_untagged_twins` is quadratic
  too (every 20 frames for 5 s after either). Breaks `DESIGN.md` section 11
  ("well under one millisecond") long before 200 items. This is X2 with
  numbers; it moves up the order. **Fix:** as in X2, one pass with a
  `gid -> instance` map per frame, and a map keyed by position and item id
  for the twins.
- **X25 (measured).** One frame each, on this i5 laptop under gamescope, new
  farm (56,856 cells, 2,502 objects, about 130 within 14 cells): near scan
  0.46 ms (every 4th frame), sweep of 600 cells 0.35 ms (the other frames),
  signature scan 1.3-1.5 ms (every 40th, together with a near scan: about
  1.9 ms), baseline on entering the farm 13-14 ms. The rig's `dev_state`
  costs 8 ms every 15 frames (X19). The host builds a 755 KB snapshot in
  0.55-0.58 s in one frame on every join and every morning; guests apply it
  in 0.6-0.9 s. Only the signature spike is over the 1 ms rule; spreading the
  signature area over 4-8 frames (X4) brings it under. The snapshot stall is
  N10's, now measured on a new farm; a late-game farm will be slower.
- **X26.** `lint-gml.py` reports `` `mod` is a reserved word `` for the
  modulo operator. `AGENTS.md` lists `mod` as a reserved word (verified for
  names), and the probe switched to `%` before it ran, so it is not known
  whether this runtime accepts `a mod b` at all. Until that is checked in the
  rig, the lint is right to refuse it; the code uses `%` everywhere. Only a
  message wording issue: say "use `%`" instead of "reserved word".

- **X27 (confirmed in the game).** A session reset (`mt_net_reset`, on any reconnect)
  calls `mt_items_reset()`, which drops `held`, while the game's storage menu
  stays open. The host frees the guest's locks on `leave`
  (`mt_items_on_leave`). The guest is back seconds later under a new number
  with no lock, its menu still open; a second player is now let into the
  same chest. Both edit it, and each one's `wo` replaces the other's version
  (whoever's signature check runs last wins): items duplicated or lost. On
  close the guest sends no `kr` (nothing is held) and does not push the
  contents at once. Same class as X22: state that a reconnect wipes while
  the game is still in the middle of using it. **Fix:** close the storage
  menu on a session reset (or keep `held` and re-request the lock after
  `welcome`). **Scenario:** `chest_lock` plus `restart_companion` with the
  menu open. **Probe:** guest opens the shipping bin, host is refused (lock
  `[32,-1]@88:34`); guest's companion restarted; after the rejoin the guest's
  menu is still open with `held` empty, the host's lock list is empty, and the
  host opens the same bin while the guest's is open. Also seen: a guest with a
  chest open does not apply the rejoin snapshot (`mt_sync_try_apply_pending`
  waits for the storage menu), so it stays un-adopted, its scan off, for as
  long as the menu is open.
- **X28 (world half confirmed in the game, 2026-12-08: the guest went offline with `session_off`, removed a fence at (132,0), rejoined; the fence was back on both sides. The loot half follows from inventory being personal; the dev commands cannot harvest).** While a guest is between losing the session and
  adopting the next snapshot, `mt_sync_tick` does not scan, so its world
  changes are never sent and the snapshot it then receives undoes them. The
  personal results stay: wood from a chopped tree, a harvested crop. With
  `reconnect`-style blips that is a resource duplication. The window is the
  reconnect time plus one snapshot (seconds). The same window exists, with
  no time limit, for a guest that wakes before the host (V15's fix throws its
  world actions away; after three dismissed "Waiting for the host's morning"
  popups it can play on, and keeps what it gathers): a host that idles at its
  summary lets a guest harvest crops and fell trees that are all back once
  the host's morning snapshot arrives. **Fix (choose):** keep scanning
  and queue changes until the new session's `wa`, then send them; or freeze
  world actions while offline (the N5 popup comes only after 30 s).
  Added 2026-12-08 (from reading): the same window opens at **every
  join**, not only after a blip. "Continue as" loads the farmhand's own
  save (`mt_farm_enter_continue`, [MtFarm.gml:441](mod/mt/gml/MtFarm.gml:441))
  and the player is in that old world, free to act, until the host's
  snapshot is requested, built, transferred and applied. Nothing holds the
  player meanwhile, and the apply waits for an open chest **without a
  limit** (`ANCHOR.get_menu(Menu.Storage) != undefined`,
  [MtSync.gml:459](mod/mt/gml/MtSync.gml:459); other menus are bounded at
  1800 frames), so a farmhand who opens a chest in the house right after
  loading can take its saved contents, close it, and get them back from
  the host's snapshot a moment later. The fix belongs with the one above:
  hold the farmhand (a "Loading the host's world" popup, as the morning
  wait does) until the first snapshot is applied, and bound the chest wait
  like the others.
- **X29.** `mt_ipc_write_game` sends an empty name while there is no player
  object; the companion then says `Player` in its hello
  ([client.rs:418](companion/src/client.rs:418)). The probe's host logged
  "player 3 joined: Player". The game-level `hi` corrects the name later, but
  the join toast and the companion logs keep "Player". Keep the last known
  name in `game.json` while `ever_in_world` is true.
- X16 is a gap in the tests only: a probe erased a far object on each side
  (fences at (124,0) and (132,0)); both removals reached the other game within
  3 s, so the sweep works today.

Checked and found fine in this pass: the game serializes machines without
their per-frame state (`last_update` is skipped, production counts days),
so objects near a player are not re-sent on every signature check.

### Sixth pass: more probes and reading (2026-12-07)

| # | Severity | Problem |
| --- | --- | --- |
| X30 | **Medium-High (confirmed)** | Switching the wallet from separate to shared (it takes effect at the next morning) loses every guest's share of that night's shipping |
| X31 | Low (security) | Password guessing runs at about 85 tries a second, and 64 idle connections lock everyone else out of joining |
| X32 | Low (privacy) | A locked session's LAN beacon still tells the network the host's name and the farm's name, which the hub's `Query` hides on purpose |
| X33 | **Medium-High (confirmed)** | Gold a guest spends or earns while its connection is down is undone when it rejoins: the host's ledger sets the old balance back. Spending is free (restart the companion, buy, rejoin) |
| X34 | Low | Every session's first day seeds the shared mine floors with seed 1, so floor N has the same layout on the first day of every session; a host reconnect also resets the seed and clears the host's pause |
| X35 | Low-Medium (confirmed) | A museum donation a guest makes while its connection is down never reaches the host: the two museums differ for good, and the farm's save does not have it |
| X36 | **Done (option b: guest sends `wg`, host unions; scenario `progress_unlock_by_guest`)** | A world unlock a guest makes (a bridge, a repaired place) never reaches the host, even while online: the two worlds differ for good, and the host's save does not have it |
| X37 | Low (from reading) | A guest's chest request has no timeout and its answer is not matched to the chest: until `kg`/`kd` comes, every chest and the bin say nothing when used; a late grant opens the chest from across the room |
| X38 | Low (tidiness) | Small players/HUD leftovers: a replaced ghost keeps the default look, the night HUD omits the local player, `control.json` keeps the password, a mid-day resync says "A new day begins" |
| X39 | **High (confirmed)** | With three or more players, a guest whose connection blips at its overnight summary comes back held at the summary for good: the host never announces that night again, and the other two players are already in the next day |
| X40 | **Done (`an` carries `hp`; scenario `animals_care`)** | Animal care by a guest never raises friendship on the host's farm: only the "petted"/"fed" flags travel, the heart points the game adds stay in the guest's copy, and the flag then stops the host from petting that day |
| X41 | **Done (host keeps removed roots per floor; `mq`/`mr`; scenario `mine_floor_late_arrival`)** | Shared mines: a player who reaches a floor after someone else broke things there gets the floor fresh, with every broken rock and box back: the same loot can be taken twice |
| X42 | Low (from reading) | A guest whose connection blips while it waits in bed is silently taken out of bed: the popup closes with no message (the reset says "reconnected", so no toast) and the others wait for it |
| X43 | **Stopgap: guests cannot open the daycare (scenario `animal_menu_guest`); real sync open.** | The animal daycare is world state but is neither in the snapshot nor synced live: a guest's "send to daycare" never reaches the host, and after the next morning the guest sees the animal both in the coop and in daycare |
| X44 | **Done (host key pinned: the host tag holds `hk`, sent in `hi`; a farmhand pins it at its first join and leaves a host with another; scenario `farm_host_key_pinned`; an older host sends none and is accepted; the relay itself does not hold the slot)** | On a relay, whoever takes the free host slot can claim the real farm's id (any `Query` returns it), and waiting farmhands rejoin automatically: they adopt that world and take gold from its `gm` |
| X45 | Low (tests, relay memory) | **Both tests done (`a_full_session_refuses_the_next_player`, `a_peer_that_stops_reading_is_dropped`); the age-based drop is in (`STALL_LIMIT`, 60 s without writer progress, unit-tested; not run in a rig), the 96 MB queue size stays: it must hold a whole snapshot, and a stuck peer now costs memory for at most a minute. A peer dropped for not keeping up used to stay connected, and unannounced to the others, for 20 s; the hub now kicks its connection at once, and a stuck writer is aborted.** No test covers a full session (8 players) or a peer dropped for not keeping up; and a peer that stops reading may hold up to 96 MB in the hub's queue before it is dropped (about 700 MB with 7 such peers on a small relay) |
| X46 | **Medium (confirmed)** | Animal changes a guest makes in the shop menus never reach the host: an adopted animal vanishes at the next morning with the gold paid for it, and a sold animal comes back while the guest keeps the money (sell it again every day); moving one to another building is undone |
| X47 | **Medium (confirmed)** | Ryis' purchases are host-owned but a guest can make them: a house upgrade or the farm expansion a guest buys is paid, then undone by the next morning's snapshot (the expansion also leaves the two farms different all day); and the snapshot lacks the second floor (`DECOR.upper_floor`), so after the host buys it guests cannot go upstairs |
| X48 | **Done (`tm` carries `us`; scenario `rain_spell_local`)** | The host's Summon Rain spell, cast anywhere (in town, the mines, a greenhouse), waters every guest's whole farm, and a guest on the farm sends that back to the host: a free watering of the farm |
| X49 | Low (docs) | README's "What works" promises shared world unlocks, animal care, placed objects and chest contents, and says the host owns the upgrades; X36, X40, X43, X46, X47, X55, X57, X59 and X61 show where that is not true yet, and "What does not (yet)" names none of it |
| X50 | **Option (a): written into DESIGN section 3; the maintainer can still choose (b)** | A farmhand is created with story mode off and keeps it off for good, which skips more than the prologue: it never gets its own pet, Adeline's first quest or the Mistril trophy, all of which DESIGN calls personal |
| X51 | **Done, heart events win (`mt_progress_fulfill_mod` takes the two scenes back out of a farmhand's history; the Dragonsworn Glade and Balor's room stay shut for a farmhand until it sees the scene itself; scenario `progress_heart_event_personal`; the unlock scenarios now use world mod 2)** | Applying the host's world unlocks marks two romance heart events as seen in every farmhand's save (Eiland's and Balor's 8-heart scenes, once the host has seen them): those farmhands can never get them, though DESIGN makes heart events personal |
| X52 | **Done (guests refused: `items.use_guard`; scenario `decor_guest_refused`; host change still reaches guests next morning)** | Wallpaper and flooring in the shared house are not synced live: the host's change reaches guests only the next morning, and a guest's change is undone then while the guest keeps the old wallpaper the game handed back (its item turns into a copy of the host's) |
| X53 | Low (tests, seen in the full run) | `tick_isolation` failed once and passed on retry: five scenario checks read the game's log once with `expect` right after an event, and the log is the game's redirected stdout, which can lag; `bad_network`'s "not in the log" check can pass falsely for the same reason |
| X54 | **Stopgap done: a guest pressing a building sign is refused with a toast (`instance.created` on `obj_farm_plate`; scenario `building_sign_guest`); syncing a removal is open** | A guest who removes a farm building ("Remove building" on its sign) gets the full refund as dropped items (blueprint, its materials, every chest's contents, feeder, furniture), but the removal never reaches the host: the building and everything in it are back the next morning. Moving a building (remove, place again) gives the host a second one |
| X55 | **Decided: only the host finishes a building (DESIGN section 3); the stopgap is the rule, not a placeholder** | A guest who finishes a construction site ("Build" once the materials are in) loses the building for the whole farm: the site's removal reaches the host, the new building does not, and the next morning's snapshot has neither; the blueprint and all materials are gone |
| X56 | **Medium (confirmed)** | A placed object (chest, fence, scarecrow, machine) is silently not created on a game whose own player, a farm animal, the pet or a townsperson stands on that spot: the game's placement check refuses it, the mod does not notice, and the next morning's snapshot removes it from the placer's world with whatever was put in it |
| X57 | **High (confirmed)** | Every change another player makes to a chest, the shipping bin or any other object with an inventory makes the receiving game drop that object's **previous** contents on the ground (or into the room's lost items): the mod erases the old object before loading the new one, and the game's erase empties storage onto the floor. Each update duplicates what was in the chest |
| X58 | **Medium-High (confirmed)** | Every snapshot a guest applies leaves the replaced chests in the game's global storage list: they are invisible but still count for crafting, and crafting takes from them first. A guest crafts from copies of the shared chests as they were on earlier mornings, so the real chests keep their items; the list grows every morning |
| X59 | **Medium-High (confirmed)** | Crafting takes materials from chests in every location, but the mod only notices chest changes in the room the player stands in: materials a guest crafts with from a chest elsewhere come back the next morning (duplicated), and what the host uses stays in the guests' copies all day |
| X60 | **Accepted, written into DESIGN section 2** | When two players change the same object at once, the loser's change is replaced by the host's version, and whatever the loser's game consumed for it (a seed, an item put into a machine, a placed chest) is gone; HANDOFF M22 only notes that gains stay |
| X61 | **Medium (confirmed)** | Rugs and paving-stone paths are never synced live: the game keeps them in separate grid arrays (`node_rug_id`) that the mod's scan never reads. A path or rug a guest lays is gone the next morning (the item with it); the host's appear on guests only the next morning; picking one up is not shared either |
| X62 | **Medium-High (confirmed)** | With two buildings of the same kind (two small coops), a change to a chest or feeder in one while the receiving player stands in the other empties that chest on the receiver and drops the update (the game throws half way); other changes draw phantom objects in the receiver's room. On the host the emptied chest is saved |

- **X30 (confirmed in the game).** Probe: separate wallets, 50 g each, 10
  turnips in the bin (400 g), the host asks for the shared wallet ("from
  tomorrow morning"), both sleep. Result: **host 300 g, guest 300 g**, where
  500 g each was expected (50 + 50 + 400). The guest's 200 g share is gone.
  What happens: the host's `mt_world_on_new_day` runs `mt_money_pay_share()`
  and then `mt_money_apply_mode("shared")` in the same frame
  ([MtMoney.gml:105-108](mod/mt/gml/MtMoney.gml:105)). The switch adds the
  ledger's gold to the pool, but the ledger still holds the guest's gold from
  before its own morning: the guest pays itself its share only in its own
  `game.new_day`, and reports it (`gr`) up to 30 frames later. The host's
  `gm` (shared, 300 g) then sets the guest's gold, which overwrites the share.
  If the `gm` arrives before the guest's own morning, the guest pays itself
  200 g with `paying` set, so the filter does not send it to the host as a
  `gd`: its wallet shows 500 g until the next `gb`, the host's 300 g.
  Breaks `DESIGN.md` section 6. **Fix:** when the plan says the night is
  split, add the guests' planned shares to the pool at the switch (the host
  knows them: `shares` of its own `ng`) and have a guest not pay a share in a
  night whose morning brings a `gm` switch; or apply the switch one frame
  after every farmhand reported its morning gold. **Scenario:**
  `money_switch_at_night` (`wallet`): the probe above, expecting 500 g on
  both. Shared to separate was also run and is right: shared 100 g, 400 g
  in the bin, separate from the next morning: 250 g each, ledger 250 g.
- **X31.** The hub waits 750 ms before it answers a wrong password
  ([hub.rs:342](companion/src/hub.rs:342), [:390](companion/src/hub.rs:390)),
  and S6 made waiting connections count against the 64 stranger slots
  (`MAX_PRE_HANDSHAKE`). That allows 64 guesses every 0.75 s, about 85 a
  second: a short password (a 4-digit number) falls in about two minutes,
  from one machine on the internet. The same 64 slots, held by connections
  that send nothing for 8 s each and then reconnect, refuse every real join
  (`drop(stream)` with no answer, [:115](companion/src/hub.rs:115)). **Fix:**
  count wrong passwords per source address (a few per minute, then refuse
  for a while), and limit slots per address (say 4) instead of only in total.
  The README already says "use a strong password on a public relay"
  (README.md:37); say the same for a host whose own port is open to the
  internet.
- **X32.** `lan::announce` puts the host's character name and the farm name
  in every beacon, also when the session has a password
  ([client.rs:495-507](companion/src/client.rs:495)). The hub's `Query`
  answer hides exactly these for a locked session ("a locked session does not
  tell strangers its names", [hub.rs:352](companion/src/hub.rs:352)).
  Anyone on the same network (a café, a dorm) sees them either way. **Fix:**
  send empty names when `locked` is true (the Join screen then shows "Private
  farm", as it does after a `Query`), or drop the hiding in `Query` and say
  in `DESIGN.md` that names are not secret.
- **X33 (confirmed in the game).** Probe: separate wallets; the guest gains
  1,000 g (1,050 g, reported, the ledger says 1,050). Its companion is
  restarted; while offline it spends 500 g (550 g). It rejoins: **1,050 g**,
  and the ledger still says 1,050. Whatever it bought it keeps. Why: while
  offline `mt_money_tick` does not run (`mt_night_active()` is false), so the
  change is never reported, and on the rejoin `mt_money_on_hello` sends the
  ledger's gold in `gm`, which `mt_money_on_mode` applies with `set_gold`
  ([MtMoney.gml:213-216](mod/mt/gml/MtMoney.gml:213)). The same happens to a
  change made in the last 30 frames before a drop (sales lost, purchases
  refunded), and in the shared wallet (offline changes skip the filter, and
  the rejoin sets the host's balance). This is the money side of X28, and
  the offline half of X22. **Fix:** the guest's own gold is the truth for
  its own changes in separate mode: on rejoin, the guest reports its gold
  (`gr`) instead of taking the ledger's, unless the host has a newer
  balance for it from a wallet switch (keep a per-farmhand version number in
  the ledger and in the `gm`). In shared mode, queue the offline changes and
  send them as `gd` after the rejoin. **Scenario:** `money_offline_spend`
  (`wallet`): the probe above, expecting 550 g after the rejoin.
- **X34.** `mt_world_reset` sets `mine_seed: 1`
  ([MtWorld.gml:40](mod/mt/gml/MtWorld.gml:40)), and only the host's
  `mt_world_on_new_day` draws a new one ([:276](mod/mt/gml/MtWorld.gml:276)).
  The probe's host showed `seed: 1` after connecting. So with shared mines on,
  every session's first day builds floor N from `1 + N * 7919`: the same
  object layout every time (the rooms differ, they come from the itinerary).
  A host reconnect (`mt_net_reset` on `welcome`) resets the seed to 1 for the
  rest of that day and also drops `st_paused` (the host's pause ends without
  a toast). Guests already on a floor keep their old layout while new floors
  use the new seed and itinerary. **Fix:** draw the seed in
  `mt_mines_host_make` (it runs on going online and every morning), and keep
  `st_paused`, `mine_seed` and `mine_itin` over a host's own reconnect.
- **X35 (confirmed in the game).** Probe: the guest's companion is restarted
  and, while offline, it donates one item (`sod`). Its museum shows 1, the
  host's 0. After the rejoin and a snapshot: **host 0, guest 1**, still
  apart minutes later. `mt_progress_on_donate` sends nothing while offline
  ([MtProgress.gml:32](mod/mt/gml/MtProgress.gml:32)), and on a rejoin only
  the host sends its list (`mt_progress_send_all`); the guest's apply only
  adds. The item is gone from the guest's bag, the host's save never records
  it, and the guest's game will not take that item again. Set rewards can
  diverge the same way. Mine depth recovers on its own (`depth_sent` is
  reset, so `md` is sent again). **Fix:** the museum only ever grows, so
  after `welcome` a guest sends its whole list (`mu`, not `r`) and the host
  applies the union (and passes new entries on, with `r: 1` so sets are
  rewarded). **Scenario:** `progress_museum_offline` (`progress`).
- **X36 (confirmed in the game).** Probe: both online, the guest fulfils
  world mod 0 (`wm_enable`, which calls the same `mt_progress_fulfill_mod`).
  After 10 s: **host off, guest on**; after a rejoin with a new snapshot,
  still host off, guest on. `wu` goes from the host only and is accepted
  from the host only ([MtProgress.gml:159-165](mod/mt/gml/MtProgress.gml:159),
  [:189](mod/mt/gml/MtProgress.gml:189)); the guest's apply only adds, and
  the snapshot does not carry world mods. So a guest that pays for a repair
  in the game (gold or items, its own cost) opens it for itself alone: the
  host and other guests cannot pass, the farm's save never has it, and the
  next session's guests do not get it either. The probe used the dev
  command, not the game's own repair screen; the code path after the
  requirement is met is the same. `DESIGN.md` section 3 says "World and
  area unlocks follow the host's story progress", so a guest is not meant to
  open them at all; the code just does not stop it. **Fix (decide first,
  then write it into `DESIGN.md`):** (a) keep the rule: while joined, refuse
  the guest's own unlock actions (the repair or bridge screens) with a toast,
  so no gold or items are spent for nothing; or (b) let farmhands unlock: the
  guest sends `wu` with its list, the host takes the union, fulfils the new
  ones and broadcasts. (a) matches the current design. **Scenario:**
  `progress_unlock_by_guest` (`progress`).
- **X37 (from reading).** `mt_items_on_interact` returns `true` (swallows
  the interaction) for every chest while `lock_wait` is set
  ([MtItems.gml:237](mod/mt/gml/MtItems.gml:237)), and only `kg`/`kd` or a
  session reset clears it. A host that stops answering for a while (loading
  a snapshot, a long hitch) leaves the guest with chests that silently do
  nothing. `kg` does not say which chest it is for (`_d.k` is ignored,
  [:431](mod/mt/gml/MtItems.gml:431)), and the S5 check only compares the
  room, so a grant that arrives after the player walked away opens the menu
  from afar. **Fix:** give up the wait after about 3 s (toast "No answer
  from the host"), match `k`, and check the distance to the chest as the
  game does before `interact`.

- **X38 (Low, tidiness, from reading).** Three small things in the
  players and HUD code: (a) `mt_ghost_failed` drops the peer's `look` so the
  same look is not applied again, but a look is only sent again when that
  player changes it, so a replaced ghost keeps the default look for the rest
  of the session ([MtPlayers.gml:335](mod/mt/gml/MtPlayers.gml:335)); ask for a
  fresh `hi` instead, or retry the look once. (b) The night HUD lists only
  the other players, not "you", and its comment talks about a ping that is
  no longer drawn ([MtUi.gml:98](mod/mt/gml/MtUi.gml:98)). (c) `control.json`
  keeps the session or join password in plain text in the exchange folder
  for as long as the folder exists; the config file holds it anyway, but the
  companion could delete `control.json` once it has read it. (d) Every
  snapshot after the first shows the toast "A new day begins"
  ([MtSync.gml:491](mod/mt/gml/MtSync.gml:491)), also one applied in the
  middle of a day after a reconnect (`wreq`), where nothing new began; say
  "Caught up with <host>'s world" when the calendar day did not change.

- **X39 (confirmed in the game, 2026-12-08).** Probe: host and two guests
  in bed, all three at their summary. Guest 1's companion is restarted; it is
  back online seconds later. Every summary button is then pressed for 60 s:
  **host and guest 2 are in the next day, guest 1 is still at its summary**
  (`held: true`, `eod_locked: true`, `gate_open: false`). Why: guest 1's
  session reset clears its `gate_open` (`mt_night_reset` from
  `mt_net_reset`), so `mt_night_tick` holds it again and reports `nr` held.
  On the host the night is already announced (`gate_open` true, one guest
  still online, so X22's reset does not happen), and `mt_night_host_check`
  only sends `ns`, never a second `ng`. At the host's morning the ready list
  is cleared, so guest 1's report is forgotten too. The only way out is to
  quit the game, and that day is lost for the farmhand. With two players
  the same blip gives X22 instead. **Fix:** the host remembers the night it
  announced (`day`); a player that reports held for a day whose `ng` was
  already sent gets that `ng` again (with its share, by farmhand id), and
  a guest never clears `gate_open` on a session reset while its summary is
  open. One fix for X22 and X39. **Scenario:** `night_drop_three_players`
  (`night`, 3 players).

- **X40 (from the game's code; the flag part confirmed in the rig).** The
  game's `Animal.pet()` sets `has_been_pat` **and** adds heart points and
  ranching XP (`assets/gml/scripts/GameplaySystems/Ranching/Animal.gml:253`);
  `feed()` does the same with `has_eaten` (`:261`). The mod sends only the two
  flags (`an`, [MtProgress.gml:89-112](mod/mt/gml/MtProgress.gml:89)). So when
  a guest pets or feeds an animal, the host's animal (the one in the farm's
  save) gets the flag, which spares it the nightly penalty
  (`Stable.gml:319-330`), but never the heart points; the guest's own gain is
  replaced by the next morning's snapshot. Worse, the flag now makes
  `can_pet()` false on the host, so nobody can give the animal its points that
  day. A farm whose animals are looked after by a farmhand never gets
  friendlier (and heart level sets produce quality). XP stays with the guest,
  which is right (skills are personal). The probe (`animal_add`, guest pets)
  showed the flag on both sides and cleared the next morning; heart points
  were not read (the dev command does not report them). **Fix:** send the
  heart-point change with `an` (`hp: +n`, or the new total) and apply it on the
  host with `add_heart_points`, host-authoritative like the other world
  changes; the host passes the new value on. Add `hp` to the `animals` dev
  command and extend `animals_care` to check it after the night.

- **X41 (confirmed in the game, 2026-12-08).** Probe: shared mines on, the
  host goes to floor 1 and breaks three objects (a box and two debris at
  (68..72, 14)); the guest then goes to floor 1. The guest's floor digest is
  **identical to the host's from before the breaks** (71 entries, host now
  68): `box@72,14`, `debris@68,14` and `debris@70,14` are all back for the
  guest. Why: floor changes are applied only to a game standing on that floor
  right now (`mt_sync_find_grid` returns `GRID` only when the floor matches,
  [MtSync.gml:528-531](mod/mt/gml/MtSync.gml:528)), and the dungeon is not in
  any snapshot ([:957](mod/mt/gml/MtSync.gml:957)); the newcomer builds the
  floor from the seed. Ore, gems and box loot can be taken once per player
  who comes later, and the two floors then differ for good (the guest's
  breaks of objects the host no longer has are dropped). `mine_rock_shared`
  only tests players who are on the floor together. **Fix:** the host keeps,
  per floor for the day, the list of removed roots (`wd` with the floor ref);
  a player entering a floor asks for it (`dungeon.floor_built`) and removes
  them before play, the same way a snapshot is applied. The list is cleared
  with the day's itinerary. **Scenario:** `mine_floor_late_arrival`
  (`mines`): the probe above, expecting the same digest.

- **X42 (from reading).** `mt_net_reset` on `welcome` runs
  `mt_night_reset`, which closes the "In bed" popup and clears `bed`
  ([MtNight.gml:22-40](mod/mt/gml/MtNight.gml:22)); the host dropped the
  player's ready on `leave`. The reset reason is "reconnected", so no toast is
  shown ([MtNet.gml:80](mod/mt/gml/MtNet.gml:80)). The player stands in the
  house wondering why, and the others' popups say "1 of 2 ready" until it
  goes to bed again. **Fix:** keep `bed` over a session reset and report
  `nr` again after `welcome` (the same idea as X22/X39), or at least toast
  "Connection lost, go to bed again".

- **X43 host half (2026-12-08)**: the snapshot carries `DAYCARE` (`serialize_daycare`/`deserialize_daycare`), so a host's daycare changes reach guests. Scenario `daycare_in_snapshot`. Live moves too: every game polls where each animal is (daycare or a building's `dyn_index`) and sends its own moves as `dc`; receivers replay them the game's way (no second breeding-treat drop, a full building refuses). The snapshot rebaselines without echoing. The guest menu guard for the daycare is gone. Scenario `daycare_guest_send` (guest to host both ways, then host to guest) failed before (the host's chicken stayed in the coop); `animal_menu_guest` now expects the guest's daycare menu to stay open.
- **Flake seen 2026-12-08**: `progress_museum` failed once after 160 s (probably `finish_night` timing out; the host's log shows the morning came) in a `progress` tag run, then passed on retry and 3 of 3 runs alone. It had passed in five earlier full runs. Not investigated.
- **Full suite on everything (2026-12-08, after X55 and X43)**: 124/124, 530 assertions. `ipc_write_failures` and `tick_isolation` each failed once and passed on retry: both are known warm-start flakes (see X53 and the `ipc_write_failures` notes), not investigated further.
- **Full suite after the tool hold, live daycare and same-day buildings (2026-12-08)**: 125/125, 536 assertions. `tick_isolation` (known flake) and `peer_guards` passed on retry; `peer_guards` failed because game p2 exited while booting (three players on 8 GB: most likely the kernel's out-of-memory kill), not an assertion.
- **Shuffled full run (2026-12-08, `--shuffle 4242 --retries 0`)**: 125/125 with no retry, so no scenario leaves state that breaks the next in that order.
- **X43 (confirmed in the game, 2026-12-08, with a temporary dev command,
  since reverted).** `DAYCARE` is saved in the `gamedata` section (the
  world; `SaveGame.gml:63-98`), but the snapshot builds only the locations,
  interiors and a few world values ([MtSync.gml:181-195](mod/mt/gml/MtSync.gml:181)),
  and no live message carries it. Probe: host adds a coop with a chicken;
  the guest sends the chicken to daycare (the game's own steps:
  `stable.deregister`, `DAYCARE.push`). Host: still 1 in the coop, 0 in
  daycare. Guest: 0 in the coop, 1 in daycare. After the night and the
  morning snapshot, **guest: 1 in the coop and 1 in daycare** (2 animals with
  daycare), host unchanged. Taking it back out on the guest merged with the
  coop copy (same animal id), so no second chicken reached the host in this
  run. So the guest's daycare choice is silently undone: the animal stays in
  the host's coop needing care, while the guest's menus show it in daycare
  too. The same holds the other way: a host's daycare change reaches guests
  only through the coop, never their daycare list. Other `gamedata` values
  are not carried either: seal offerings (`SEAL_INVENTORIES`, tied to quests,
  which `DESIGN.md` keeps personal, so probably right), `PROPS.world`,
  Saturday market vendors, fish traps, `ALL_UNLOCKS` and the world facts
  (X36). **Fix:** decide per value in `DESIGN.md` section 3 (the table has no
  row for the daycare); for the daycare, carry `serialize_daycare()` in the
  snapshot and send a small message when a player moves an animal in or out,
  applied on the host. **Scenario:** `animals_daycare` (`progress`), with a
  `daycare` dev command like the probe's.

- **X44 (security, from reading).** README.md:79 says anyone who can reach
  a relay (or knows its password) "can host there while you are not". The
  consequence goes further than a stray session: (1) `Query` answers the
  farm id to anyone, also for a locked session ([hub.rs:358-366](companion/src/hub.rs:358));
  (2) the host's `hi` is checked only by that id (`mt_farm_check_host`,
  [MtFarm.gml:622](mod/mt/gml/MtFarm.gml:622)); (3) a farmhand whose host
  left keeps retrying every `RETRY_DELAY` while the player waits ("Keep
  waiting"). So a stranger who hosts on the relay with the real farm's id
  is joined automatically by the waiting farmhands: they adopt the stranger's
  world, apply its `gm` (any gold), and save that at their next night. The
  farmhand's character data stays its own, but its gold and its copy of the
  farm are the stranger's. **Fix:** pin the host: the host's companion makes
  a key pair once per farm (kept in the host tag), sends the public part in
  `hi`, and a farmhand stores it in its own tag at the first join and refuses
  any other later. Cheaper first step: the relay keeps the host slot for the
  last host's `host_key` for a while (say 10 minutes) after it leaves.
  *Note (fix pass): the cheaper first step needs more than the relay: a relay host sends `host_key: None` (`client.rs`) and a local hub's key is random per start, so the relay has nothing stable to remember. A persistent per-farm key in the host tag has to exist first.*

- **X45 (tests, relay memory; from reading).** `companion/tests` cover
  refusals (password, protocol, foreign host, oversize first frame, guessing),
  sessions, blobs, relays and unreliable sends, but not "the session is full"
  ([hub.rs:539](companion/src/hub.rs:539)) and not the slow-reader drop in
  `push` ([:178-195](companion/src/hub.rs:178)); neither does any rig
  scenario. `QUEUE_BYTES_LIMIT` is 64 MB + 32 MB per peer
  ([:29](companion/src/hub.rs:29)), sized so that a whole snapshot fits. A
  connection that stops reading (a crashed or hostile client whose socket
  stays open) is only dropped after 96 MB has piled up for it; with ordinary
  traffic (poses, a snapshot each morning) that takes hours, and a relay on a
  small VPS with several such peers can run out of memory first. **Fix:**
  add both tests (`session_full_is_refused`, `slow_reader_is_dropped` with a
  small limit through a test hook); also drop a peer whose oldest queued
  frame is older than, say, 60 s, whatever the byte count.

- **X46 (animals bought, sold or moved by a guest; confirmed).** The adoption
  menu (`UI/Anchor/Menus/AdoptionMenu.gml:172`, `adopt_animal_to_building`)
  takes the gold with `ARI.modify_gold(-cost)` and at once registers the new
  animal in the chosen building: `find_building(idx).stable.register(baby)`.
  The building is a node on the farm grid, but the mod never syncs buildings
  live (`mt_sync_object_synced` returns false for `ObjectCategory.Building`,
  [MtSync.gml:619](mod/mt/gml/MtSync.gml:619): "placed overnight: they travel
  with the morning snapshot"), and the guest is in town, far from the farm,
  so no scan would see the building change anyway. The host's coop stays as
  it was. At the next morning the guest applies the host's snapshot, whose
  coop has no such animal: the animal is gone and the gold with it (separate
  wallet: the guest's own; shared wallet: `gd` already took it from the
  pool). Selling is the mirror image and worse: `SellAnimalsMenu.gml:138`
  (Hayden's shop) calls `v.stable.deregister(v)` and then
  `ARI.modify_gold(value)`. The guest is paid (its own gold, reported to the
  ledger with `gr`, or the shared pool through `gd`), the host's coop still
  has the animal, and the next morning's snapshot gives it back to the guest,
  who can sell it again: gold from nothing, every day. Moving an animal to
  another building (`AnimalMenu.gml:411`, deregister + register), renaming
  it or changing its cosmetic in the animal menu are undone the same way,
  harmlessly. Same pattern as X43 (daycare) and X36 (unlocks). The comment's
  premise also does not cover this: a building is placed overnight, but its
  contents change during the day. Placing a blueprint is fine: it writes
  ordinary objects (turn-in box, filler) that travel as `wo`. Finishing it
  is not: the building is written at once by whoever presses "Build" (X55).
  **Fix (choose):** (a) send adoption, sale and move to the host (new
  messages with the animal's `idx`, or kind, variant, sex, name and building
  index for a new one), let the host apply them and pay or refuse, and have
  the guest's copy follow; or (b) block the adoption, sale and move menus on
  guests with a short notice (simplest; DESIGN section 3 makes animals
  host-owned, so this is a rule to write there either way). **Test first:** a `farmhand` scenario: the guest adopts
  through the menu's own function (a dev command calling
  `adopt_animal_to_building`), the host checks `get_all_animals()`, then a
  night, then both counts match and the guest's gold is right; the same
  with a sale (`stable.deregister` + `modify_gold`): after the night the
  animal must not be back while the gold stays.
  **Probe (2026-12-08, rig, `probe_owned`, separate wallets):** the guest
  "adopts" a chicken (500 g, registered in the coop) and has 2 animals, the
  host 1; the next morning the guest has 1 again and its 500 g stay spent.
  The guest then "sells" the host's chicken (+350 g, 0 animals); the host
  still has it, and the next morning the guest has the chicken back and
  keeps the 350 g: the sale can be repeated every day.

- **X47 (Ryis: house upgrades and the farm expansion; confirmed).** DESIGN section 3 makes the
  house upgrades host-owned, and the snapshot sends `home_upgrade:
  DECOR.size_upgrade` ([MtSync.gml:188](mod/mt/gml/MtSync.gml:188)), applied
  at [:328](mod/mt/gml/MtSync.gml:328). The game keeps a second flag next to
  it, `DECOR.upper_floor` (saved in the player section,
  `Serialization/SaveGame.gml:122`), which the snapshot leaves out. It
  unlocks the three upstairs rooms (`home_location_is_unlocked`,
  `GameplaySystems/Decor.gml:453`) and picks the house layers
  (`RoomService/setup_room.gml:331-337`). A farmhand is created with it
  false and nothing sets it, so once the host has bought the second floor
  (Ryis, `objects/ledgers/obj_ryis_store.gml:119`) the guests' copy of the
  shared house has no upstairs: they cannot reach the furniture and chests
  the host puts there. The reverse: Ryis also sells house upgrades to a
  guest (`:117`, `DECOR.apply_house_upgrade` + `ARI.modify_gold(-cost)` +
  the materials). The guest pays and gets the bigger house, but it is not
  sent; the next morning's snapshot puts the host's size back and the
  guest's gold and materials are gone. The farm expansion is the same and
  bigger: Ryis sells it to anyone (`obj_ryis_store.gml:310`), and
  `expand_farm()` (`scripts/FarmExpansion.gml:7`) sets `FARM_EXPANDED`,
  erases the fence region's objects and loads `expansion_patch.json` into
  the guest's farm grid while the guest stands in Ryis' shop. The mod's scan
  only covers the room the player is in and takes a fresh baseline on room
  entry, so none of it is ever sent: for the rest of the day the guest's farm
  has no fence where the host's has one (things placed there travel as `wo`
  into cells the host cannot use), and the next morning's snapshot sets
  `farm_expanded` and the grid back to the host's. The guest's gold
  (`EXPANSION_COST`) and materials are gone. (`DECOR.variant`, the house's look,
  is not sent either: a farmhand's copy of the house may look different from
  the host's. Cosmetic.) **Fix:** add `upper_floor` (and `variant`) to the
  snapshot and apply them before the home grids load; for purchases by a
  guest, either block Ryis' house and expansion pages on guests with a
  notice (simplest) or send the purchase to the host (as for X46). **Test first:** `sync` scenario: the host
  sets `DECOR.upper_floor = true` (dev command), a guest joins, the guest's
  `home_location_is_unlocked(LocationId.PlayerHomeUpperCentral)` is true.
  **Probe (2026-12-08, `probe_owned`):** the guest calls `expand_farm()`
  after paying 1000 g: `FARM_EXPANDED` true on the guest, false on the
  host; the next morning false on the guest too, the 1000 g not returned.

- **X48 (rain spell; confirmed).** `tm` carries the host's
  `WEATHER.weather` ([MtWorld.gml:85](mod/mt/gml/MtWorld.gml:85)), and a guest
  applies a different value with `WEATHER.set_weather(_d.w)`
  ([:225](mod/mt/gml/MtWorld.gml:225)). In the game, `set_weather` waters as
  a side effect (`GameplaySystems/Weather.gml:99-112`): for rain it calls
  `water_all(GRIDS[LocationId.Farm])`, or `water_all(GRID)` (only the room
  the caster is in) when `under_spell` is set. Summon Rain
  (`Spells.gml:51-62`) sets `under_spell` and a storm. It can be cast on the
  farm and in any outdoor place, the mines or a greenhouse
  (`is_rain_spell_target`, `Weather.gml:924`). So when the host casts it in
  town or in a greenhouse, the host waters that place only, but the next
  `tm` makes every guest's game call `set_weather(storm)` without
  `under_spell`: each guest waters its **whole farm**. A guest standing on
  the farm then reports the watered soil (`wt`) and the host's farm is
  watered too. The spell's end (room change or timer) sets the forecast
  weather back on the host and the guests follow, but the watering stays.
  When the host casts it on the farm the result is the same as single
  player. A guest's own cast is undone by the next `tm` (its rain stops at
  once) but waters only what it should. Small, but it changes the game's
  economy. **Fix:** send `under_spell` in `tm`; a guest that gets the
  host's spell weather sets `WEATHER.weather` and the atmosphere directly
  (`set_atmosphere`), without `set_weather`'s watering. Rain from the
  forecast still goes through `set_weather` on every game as today.
  **Probe (2026-12-08, rig, `probe_rain`):** the host tills 24 soil cells
  on the farm, the guest stands on the farm, the host goes into its house
  and calls `cast_spell(Spell.SummonRain)` there (the probe calls it
  directly; in play the targets are outdoor places, the mines and
  greenhouses, the mechanism is the same: `under_spell` waters only the
  caster's room). Before: 0 of 24 wet on both. 10 s later: the guest has
  storm weather without `under_spell` and 24 of 24 wet, and the **host's**
  farm is 24 of 24 wet too, which its own spell did not do.

- **X49 (README; docs).** README "What works", row *Shared progress*: "world
  unlocks (bridges, repaired places) and animal care are shared". A guest's
  unlock never reaches the host (X36), animal care shares the flags but not
  the friendship (X40), and the daycare (X43) and animals bought or sold by
  a guest (X46) are not shared at all. "How it works" / *Play*: "The host
  owns the shared farm, time, weather, upgrades and decor": a guest can still
  buy house upgrades and the farm expansion, and loses them the next morning
  (X47). Players who read the README will expect these to work. **Fix:**
  with each of those fixes, or now as a stopgap, add one line to "What does
  not (yet)": "Changes a guest makes to animals, the daycare, house upgrades,
  the farm expansion or world unlocks are not shared yet and are undone the
  next morning; let the host do them." Remove it when the fixes land.
  Added 2026-12-08: the row *One shared farm* says "objects placed, removed
  or damaged ... chest contents" are shared live; rugs and paths are not
  (X61), chest contents duplicate on every update (X57) and are not shared
  when crafting takes from them in another room (X59). "Buildings placed
  during a day reach the other players with the next morning's snapshot"
  holds only for the host's (X55: a guest's is lost).

- **X50 (farmhands and story mode; confirmed).** DESIGN section
  3: "A farmhand starts without the prologue". `mt_farm_enter_create` sets
  `global.__story_enabled = false` before `Setup.enter_game`
  ([MtFarm.gml:383](mod/mt/gml/MtFarm.gml:383)) and restores it only at the
  title, for later solo games ([:496](mod/mt/gml/MtFarm.gml:496)). The game
  saves the flag (`story_enabled` in `gamedata`, `SaveGame.gml:71`) and loads
  it back (`LoadGame.gml:56`), so the farmhand save has story mode off for
  good. That flag gates every scene with `requires_story_mode = true`
  (`Mist.gml:290`), 19 of them in `fiddle/cutscenes.toml`. Most are the main
  story's world steps (seals, ruins, weathervane, priestess quarters), which
  must stay with the host. But some are personal by DESIGN section 3:
  `pet_dream` and `pet_arrival` (the farmhand never gets a pet; "Mail,
  cosmetics, mount, pet" are personal), `adeline_quest_board` (starts the
  quest `greet_the_townsfolk` and the journal tutorial; quests are personal)
  and `mistril_rank` (the `mistril_star_trophy` at renown 100; renown is
  personal). Heart events do not need story mode and still play. Whether this
  is wanted is the maintainer's call. **Fix (choose):** (a) write it down:
  DESIGN and README say farmhands play without the main story, including the
  pet; or (b) keep story mode on in the farmhand save and skip only the
  world-changing scenes. MMAPI has no hook that vetoes a scene (the catalog
  has `date.cutscene` only), but the game skips a scene that is already in
  `MIST.scene_history` unless it `can_repeat` (`Mist.gml:288`): put the
  host-only ids in the farmhand's history when it is created
  (`farm_introduction`, the seal and ruins scenes, `find_the_weathervane*`,
  `priestess_quarters_pt_1`, `dragon_tablet_pt_1`, `the_unusual_tree_*`).
  (b) needs a check that the scenes the prologue would have played leave
  no other flags the later story expects.

- **X51 (world unlocks write heart events; confirmed).** A guest
  applies the host's `wu` list by calling the game's `fulfill_requirement`
  on each requirement of each newly unlocked world mod
  ([MtProgress.gml:126-137](mod/mt/gml/MtProgress.gml:126)). For
  `SeenCutscene` that is `MIST.mark_scene_has_played(id)` plus
  `trigger_scene_object_removals(id)` (`StoryExecutor.gml:321`, case
  `Requirement.SeenCutscene`); named requirements are aliases that resolve
  to it (`fiddle/requirements.toml`). Almost all world mods hang on the
  story's own repair scenes (`repaired_inn` = `repair_the_inn_pt_2`, and so
  on), which a farmhand never plays anyway (X50). Two hang on romance heart
  events: `dragonsworn_glade` needs `unlocked_dragonsworn_glade` =
  `seen_cutscene = "eiland_eight_hearts"`, and `balors_room_post_scene` needs
  `seen_cutscene = "balor_eight_hearts"` (`fiddle/world_mod.toml:251`,
  `:268`). Once the host has seen either, every farmhand's scene history
  gets it on the next `wu`, and the game never offers it again
  (`Mist.gml:288`, `!scene_history.contains(id) || can_repeat`): the
  farmhand loses that heart event for good, although DESIGN section 3 lists
  "Story scenes and heart events seen" as personal. **Fix:** for
  `SeenCutscene` (and aliases that resolve to it) do not write the scene
  history; enable the world mod's layers directly instead, or keep a
  mod-side "unlocked by the host" set and filter `world_mod_enabled` through
  it. At least, skip the two heart-event ids. **Test first:** a `progress`
  scenario: the host marks `eiland_eight_hearts` as played (dev command),
  a guest joins, then `MIST.scene_history.contains("eiland_eight_hearts")`
  must be false on the guest while `dragonsworn_glade` is unlocked there.
  **Probe (2026-12-08, `probe_owned`):** the host marks
  `eiland_eight_hearts` played (which opens the Dragonsworn Glade); after
  joining, the farmhand has the glade **and** `eiland_eight_hearts` in its
  scene history.

- **X52 (wallpaper and flooring; confirmed).** Using a wallpaper
  or flooring item in the house runs `DECOR.apply_wallpaper` /
  `apply_flooring` (`GameplaySystems/Decor.gml:212`, `:270`): it drops the
  old one as an item (`obj_item` at `misc/wallpaper_spawn_point`), records
  the new one in `DECOR.wallpapers[location]` and swaps the room's tileset.
  None of that is a grid change, so the mod's scan never sees it; only the
  snapshot carries `DECOR.wallpapers` / `floorings`
  ([MtSync.gml:189-190](mod/mt/gml/MtSync.gml:189), applied at
  [:350-351](mod/mt/gml/MtSync.gml:350)). So the host's new wallpaper reaches
  the guests the next morning, not when it is put up. A guest's new
  wallpaper never reaches the host and is replaced by the host's the next
  morning; the item the guest used is gone, and the old wallpaper the game
  handed back is a dropped item (announced with `id`, so anyone can pick it
  up): the farm gains a copy of the host's wallpaper and loses the guest's.
  DESIGN section 3 puts the house with the host, and README says "The host
  owns ... decor". **Fix:** send a `wp` message (location, wallpaper or
  flooring name, door mold, infusion) from the player who applies it; the
  host applies it with `return_*=false` and relays it; or, simpler, refuse
  wallpaper and flooring items in the house on guests (MMAPI
  `items.use_guard`). **Test first:** host applies a wallpaper (dev command
  calling `DECOR.apply_wallpaper` in `player_home`), the guest's
  `DECOR.wallpapers.player_home.wallpaper` matches within a few seconds.
  **Probe (2026-12-08, `probe_owned`):** the guest applies
  `basic_v1` in the house: the guest shows it, the host keeps
  `default_v1`; the next morning the guest is back to `default_v1`.

- **X53 (log checks race the log; seen 2026-12-08).** Full run, warm games:
  `tick_isolation` FAILED with "the clock step did throw on the host" and
  passed on the retry (cold). The host's stdout in
  `<rig>/failures/tick_isolation/p1_p1.out` does have the warnings, two of
  them before the guest joined; they were not in what `Game.log()` read at
  the moment of the check. `Game.log()` reads the game's redirected stdout
  from the scenario's offset ([gametest/__init__.py:291](tools/gametest/__init__.py:291)),
  so a line written a moment earlier may not be there yet, and MMAPI logs a
  rate-limited warning only on the 1st, 61st, 121st... call
  (`mmapi_warn_rate_limited`, `mmapi.gml:141`). Five checks read the log
  once with `expect` instead of waiting: `tick_isolation.py:26` and `:35`,
  `tick_isolation_entry.py:21`, `farmhand_offline_refused.py:25`, and
  `bad_network.py:95`, which checks that "session ended" is **not** in the
  log: a late line makes that pass falsely. **Fix:** positive checks wait
  (`until(lambda: "..." in host.log(), ..., 10)`); for the negative one, ask
  the game instead of its log (a dev-state counter of sessions ended), since
  "session ended" is an INFO line and the mod's own log file flushes those
  only every 20 lines (`mmapi.gml:154-159`).

- **X54 (removing a building as a guest; confirmed).** The
  sign in front of every farm building (`objects/obj_farm_plate.gml`) offers
  "Remove building". Unless a stable still has animals, it drops at the
  building: the blueprint item (`drop_item(bp_item_spawner, ...)`), every
  material of the blueprint's `turn_in_box_recipe` (a full refund), the
  contents of every chest inside (`slot.drain()`), the auto-feeder with its
  feed, the Ocarina sprite statue with its essence, and for a greenhouse or
  mini museum every piece of furniture (`poof_furniture_to_items`); then it
  erases the building. On a guest, the drops are new loose items, announced
  with `id` and takeable by anyone. The erase is a change of a
  `ObjectCategory.Building` node, which the scan sees but never sends:
  `mt_sync_scan_cell` publishes `wd` only `if (mt_sync_object_synced(_old))`
  ([MtSync.gml:688](mod/mt/gml/MtSync.gml:688)), false for buildings
  ([:619](mod/mt/gml/MtSync.gml:619)). The interior's chests are drained in a
  grid the guest is not standing in, so they are not sent either. The host
  keeps the building with all its contents, and the next morning's snapshot
  gives it back to the guest. So every removal copies the building's
  materials, its storage and its furniture, and it can be done every day.
  Done in good faith the result is still wrong: the game's way to move a
  building is to remove it and place the blueprint again; the new blueprint
  travels as `wo`, the host builds it overnight, and the farm now has two.
  **Fix:** send building removal to the host (a `wd` for buildings, with the
  host running the same refund and broadcasting the drops), or refuse
  "Remove building" on guests (`object.interact` override on the sign, or
  the `ui.menu_opened` popup). The comment at `mt_sync_object_synced` ("placed
  overnight: they travel with the morning snapshot") is only true for
  placing. **Test first:** a `sync` scenario: host builds a coop
  (`animal_add` without the chicken, or a dev `put` of a building), the guest
  erases it, the host must not still have it (today it does), and no
  refund may exist on both sides.
  **Probe (2026-12-08, `probe_owned`, the removal half):** the guest
  erases the coop from the farm grid: the guest has 0 buildings, the host
  still 1 (no `wd` is sent for a building). The refund half is from the
  game's code only.

- **X55 (a guest finishing a building; confirmed).** A placed
  blueprint becomes a construction site of ordinary objects (turn-in box,
  filler), which sync as `wo`. Once its materials are in
  the turn-in box, interacting with it offers "Build"
  (`GameplaySystems/Data/Grid/GridActions/Interact.gml:356-402`): the game
  drains the materials (`inventory_drain_ingredients`), removes the site
  (`remove_blueprint_from_location`) and writes the finished building into
  the farm grid **at once** (`GRIDS[LocationId.Farm].write_node(...,
  building_on_finish, ...)`), not overnight. On a guest, the scan then sees
  the site's objects disappear and sends `wd` for each (they are synced
  kinds), and sees the building appear, which it does not send
  (`mt_sync_object_synced` is false for `ObjectCategory.Building`,
  [MtSync.gml:619](mod/mt/gml/MtSync.gml:619)). The host erases the site
  (the turn-in box with all its materials) and gets no building. The next
  morning's snapshot has no building and no site: the blueprint, every
  material and the building are gone for the whole farm. The guest did
  nothing unusual, so this will happen in normal play whenever the guest is
  the one who presses Build. (When the host builds, the guests see the site
  vanish at once and the building only the next morning: odd but not lost.)
  **Fix:** send buildings like other objects while the building has no
  interior yet, or route "Build" to the host: the guest sends a request
  with the site's top-left, the host runs the same code and the building
  comes back with the next snapshot; until a fix lands, refuse "Build" on
  guests. Either way the same message also serves X54. **Test first:**
  `sync` scenario: the guest writes a building on the farm (dev `put` with a
  building id, or the `probe_owned` "build" step below), the host must have
  it; and a construction site finished by the guest must leave the host
  with the building.
  **Probe (2026-12-08, `probe_owned`, the building half):** the guest
  writes a `SmallCoop` on the farm (`can_write_building`, then
  `write_node`): the guest has 2 buildings, the host 1; the next morning
  the guest has 1 again. The construction site's `wd` half is from the
  game's code (its objects are furniture, `object_prototypes/
  furniture.toml`, so they are sent).
- **X56 (a placed object refused by the receiving game; confirmed).** `mt_sync_apply_object`
  ([MtSync.gml:832](mod/mt/gml/MtSync.gml:832)) erases an older object at
  the same root and calls `_grid.load_objects`, which for furniture calls
  `write_furniture_to_location`
  (`GameplaySystems/Data/Grid/Furniture.gml:571`). That runs the same
  placement test as a player's hand (`furniture_test_flag_mask`,
  `Furniture.gml:1987`) with `ignore_ari = (grid != GRID)`: when the
  receiving game is in that room, any `obj_ari`, `obj_player_animal`,
  `obj_pet` or `par_NPC` overlapping the footprint makes it return
  `undefined` (`:2002-2009`). Ghosts (`obj_mt_player`) are not in the list,
  so on the placer's screen the spot looks free, but on the receiving game
  its own player may stand there, and animals, the pet and townspeople walk
  on their own in every game, so their spots differ. Chests, fences,
  scarecrows and machines are all furniture (`object_prototypes/
  furniture.toml`); only rugs skip the test. The result of `load_objects`
  is never checked: the host has already numbered the change and passed it
  to the other guests, records it in `last`, and has no object. Nothing
  retries until the object's signature changes again (putting something
  into the chest sends it again, and that may then succeed). An object
  that never changes again (a fence, a scarecrow, a sprinkler-type
  machine) stays missing on the host, and the next morning's snapshot
  removes it from the placer: the item is gone. When the host places and a
  guest refuses, only that guest lacks it until morning. **Fix:** after
  `load_objects`, check `mt_sync_find_by_root`; on a miss keep the change
  in a small retry list tried each second and on room entry (the test is
  skipped for a grid that is not the current room, so a change to another
  room never fails this way). On the host, a refused change should not be passed on as applied.
  **Test first:** `sync` scenario: the host stands still on a free cell,
  the guest puts a chest on exactly that cell (dev `put`), then the host
  steps away; the host must have the chest within a few seconds, and after
  a night both games must still have it.
  **Probe (2026-12-08, rig, `probe_place`):** host standing at cell
  (100, 100) on the farm, the guest five cells away puts
  `basic_wood_chest_light` at (100, 100): the guest has it, the host has
  nothing after 4 s, and still nothing 6 s after the host stepped away to
  (110, 110). Control (`probe_place_ctl`): the same chest put at a free
  cell (106, 100) is on the host within 4 s.
  The same refusal hits an **update**, and there it deletes: the old
  object is erased first ([MtSync.gml:842](mod/mt/gml/MtSync.gml:842)),
  so if the rewrite is refused the receiver has no object at all until
  another update comes. Probe `probe_binlost` (2026-12-08): the guest's
  character teleported so that its box overlapped the bin's footprint by
  one pixel; the host shipped 5 items; the guest's farm then had **no
  bin** (`STORAGE_NODES` 22 to 21) even after it stepped away, until the
  host's next shipment recreated it. `probe_binreach` showed that
  position is inside the bin's own blocked cells, which walking cannot
  reach (flush against the bin the game's test is clear), so for
  chests and the bin this needs a character pushed into it; it matters
  for objects whose footprint has walkable cells (`collision_grid`
  values with `0`s in `furniture.toml`) that change state. The same fix
  covers it: check the result, and never erase before the new version is
  known to fit.
- **X57 (chest contents duplicated on every remote update; confirmed).**
  `mt_sync_apply_object` ([MtSync.gml:832](mod/mt/gml/MtSync.gml:832))
  applies a `wo` for an object that already exists by erasing it
  (`erase_object_node(_grid, _existing)`, `:842`) and loading the new
  version. In the game, erasing a storage node is the "pick it up / break
  it" path: `erase_object_node_data`
  (`GameplaySystems/Data/Grid/__GridGeneral/GridUtils.gml:287-322`) drains
  every slot and **drops the items** (`drop_item_to_ground` when the grid
  is the current room, otherwise into `grid.lost_items`, which the game
  spawns on the next visit). A chest's or the bin's signature changes each
  time someone puts something in or takes something out
  ([MtSync.gml:740](mod/mt/gml/MtSync.gml:740),
  [:759](mod/mt/gml/MtSync.gml:759)), so every such change makes every
  other game drop the chest's old contents and then load the new ones: the
  old contents now exist twice. It goes both ways (host to guests, guest to
  host), for chests, the shipping bin, the auto-feeder and anything else
  with an `inventory` (`Furniture.gml:869`). Sharing a chest is ordinary
  co-op play, so this will happen all the time; with the bin, the dropped
  copies can be picked up and shipped again. `mt_sync_apply_delete`
  (`:859`) has the same drop, which is only right when the receiver's copy
  still held something the remover's did not. No scenario sees this: the
  rig's world digest (`mt_sync_digest`, `MtDev.gml`) compares object ids,
  hit points and growth stage, not inventories or loose items, and no
  scenario changes a chest's contents from the other side. **Fix:** never let an
  update erase storage: when the incoming object has the same object id
  and root, replace the inventory in place (`node.inventory.deserialize`)
  and the other fields, instead of erase-and-load; otherwise empty the old
  node's inventory (and drop it from `STORAGE_NODES`) before the erase so
  that the erase drops nothing. For `wd` of a storage object, empty it
  first as well: the remover already handled its contents. **Test first:**
  `sync` scenario: the guest puts a chest, adds 5 items, then 3 more; the
  host must have 8 in the chest and no item on the ground or in the farm's
  `lost_items`, and the same with the roles swapped.
  **Probe (2026-12-08, rig, `probe_chestdup`):** guest's chest at
  (106, 100), host on the farm. The guest adds 5 turnips: host chest 5,
  nothing on the ground. The guest adds 3: host chest 8 **and one item
  stack on the ground** (the 5 old turnips). The host goes into its house,
  the guest adds 2: host chest 10 and the farm's `lost_items` now has 2
  entries (the dropped 8, and the stack left lying when it left), which
  the game spawns when the host returns.
  **Second probe (2026-12-08, `probe_bindup`, host to guest, the
  shipping bin):** both players stand just below the farm's bin. The host
  ships 5 turnips: both bins 5, guest inventory 1. The host ships 3 more:
  both bins 8, and the guest's inventory is **6**: the 5 old turnips were
  dropped next to the guest and its character picked them up on its own.
  The bin still holds them, so they are sold at night and kept.
- **X58 (stale chests after a snapshot; confirmed).** The game keeps every
  object with an inventory in `STORAGE_NODES`
  (`GameplaySystems/Data/Grid/Furniture.gml:869`) and every machine in
  `FACTORIES` (`:818`); a node leaves those lists only through
  `erase_object_node` (`GridUtils.gml:285`, `:322`), and the lists are
  cleared only when a game starts (`objects/Game.gml:28`, `:74`).
  `mt_sync_apply_snapshot` ([MtSync.gml:289](mod/mt/gml/MtSync.gml:289))
  builds new grids and loads them, which pushes the snapshot's chests, but
  never removes the replaced grids' nodes. Some of them stay in the list
  (in the probe 3 on joining, then 4 more every morning; presumably the
  ones in the interiors and the house). Crafting counts and spends chest
  contents through that list (`maximum_fulfillment_for_component` and
  `pay_component_costs`, `GameplaySystems/Recipe.gml:240`, `:282`), and the
  stale nodes come first in it. So a guest crafting at home can use the
  copies of the shared chests as they were on earlier mornings: the
  crafting menu shows more than there is, and what it spends comes out of
  the invisible copies while the real chests keep their items. The same
  goes for `shipping_bins()` (`Ari.gml:1156`, built from the list): a
  stale bin that still held items when a mid-day snapshot replaced it
  (a reconnect) is sold again at that guest's night (from reading, not
  probed). Stale machines in `FACTORIES` are run every morning
  (`NewDay.gml:251`) for nothing. **Fix:** at the start of
  `mt_sync_apply_snapshot`, remove from `STORAGE_NODES` and `FACTORIES`
  every node that belongs to a grid about to be replaced (the old
  `GRIDS[_loc]` and every old `DYNAMIC_GRIDS` entry, child grids
  included), or rebuild both lists from the new grids once they are
  loaded. **Test first:** `sync` scenario: after joining and after each of
  two nights, every entry of `STORAGE_NODES` on the guest must be a node of
  a current grid (`node_parent` at its top-left), and the guest's
  `maximum_fulfillment_for_component` for an item must equal the host's.
  **Probe (2026-12-08, rig, `probe_stale`):** host alone 19 storage nodes,
  all live. Guest after joining: 22, 3 stale (2 of them crafting chests).
  The host puts 7 turnips in each of its crafting chests (77). Guest after
  night 1: 27 nodes, 7 stale holding 7 turnips; night 2: 31 nodes, 11
  stale holding 28 turnips. The guest's crafting count for turnips is
  live 21 + stale: 28, then 49. The host's stays at 20 nodes, 0 stale.
  Same family, from the game's code only: `initialize_grid`
  (`GridInitialize.gml:8-27`), which the snapshot calls for every
  location, **appends** that location's forage and dig-site positions to
  the global `FORAGEABLES.candidate_positions` and
  `ARCHAEOLOGY.dig_sites_per_room` lists, which are never reset. On a
  guest they grow by one full copy every morning; `spawn_forageables`
  walks the whole list at each of the guest's own (discarded) new days and
  counts duplicates as present forage. Harmless to the world (the host's
  morning replaces it) but it grows for the length of a session. Reset
  `FORAGEABLES.candidate_positions[_loc]` and
  `ARCHAEOLOGY.dig_sites_per_room[_loc]` before each `initialize_grid` in
  the snapshot apply.
- **X59 (chest changes in other rooms; confirmed).** The crafting menu
  counts and spends materials from every chest whose `use_in_crafting` is
  on (the default for the player's chests), in any location:
  `pay_component_costs` loops over all of `STORAGE_NODES`
  (`GameplaySystems/Recipe.gml:282`; called from
  `UI/Anchor/Menus/CraftingMenu.gml:979` and `Recipe.gml:453`). The mod
  sees a chest change only by its signature: near the player
  ([MtSync.gml:716](mod/mt/gml/MtSync.gml:716)) or in the storage sweep,
  which skips every node that is not in the current grid
  ([:759-770](mod/mt/gml/MtSync.gml:759)). A room entry takes a new
  baseline and forgets all signatures (`mt_sync_baseline`, `_s.sigs = {}`),
  so the change is not sent later either. Crafting at home with materials
  in a farm chest (or the other way round) therefore never reaches the
  others: a guest's used materials are back in the chest the next morning
  (the host's snapshot never lost them), and materials the host used stay
  in every guest's copy of the chest until then, where a guest can still
  take them. **Fix:** check storage signatures over all of
  `STORAGE_NODES` that belong to a shared grid, not only the current one
  (one node per few frames, as now, keyed by grid ref and root, and kept
  across room changes), or, more cheaply, compare the totals of all crafting
  chests around `pay_component_costs` (a `CraftingMenu` close or the craft
  itself) and send every chest that changed. Needs X58 first, or the stale
  nodes would be sent too. **Test first:** `sync` scenario: a chest on the
  farm with 10 items, the guest goes into its house and removes 4 from that
  chest's node (what crafting does); within a few seconds the host must
  have 6, and after a night both must have 6.
  **Probe (2026-12-08, rig, `probe_craftaway`):** chest 10 on both. The
  guest, in the house, takes 4 from the farm chest: guest 6, host 10 after
  6 s, still 10 after the guest walked back onto the farm; next morning
  both 10: the guest has its 4 back.
- **X60 (the losing side of a conflict loses what it spent; from
  reading).** `mt_sync_host_receive`
  ([MtSync.gml:973](mod/mt/gml/MtSync.gml:973)) answers a guest's change
  to a key someone else changed since the guest's last seen number with
  the host's version, and the guest's game applies it. That is right for
  the world, but the guest's game already took the cost of its own change
  out of the player's inventory: the seed it planted on the same cell, the
  ore it put into a furnace the host was filling, the chest it put down on
  the same root (with whatever it then put in, which also meets X57's
  erase). M22 noted that gains stay; costs are lost the same way. It needs
  two players on the same object within one round trip, so it is rare
  outside a test. **Fix (if wanted):** when the host answers with its
  version, the guest compares the object it had with the one it gets and,
  for the few cases that consume an item (a crop where it planted, a
  machine's `production_request`, a placed furniture it no longer has),
  gives the item back; or note it in DESIGN section 2 as accepted.
- **X61 (rugs and paths; confirmed).** The game stores rug-type furniture
  in its own layer, `node_rug_id` / `node_rug_parent`
  (`GameplaySystems/Data/Grid/__GridGeneral/Grid.gml:20-21`), so a chair
  can stand on a rug. 146 prototypes are rugs (`rug = true` in
  `object_prototypes/furniture.toml`), among them all 42
  `color_paving_stone_v*` farm paths, doormats and area rugs. The mod's
  change detection reads only `node_object_id` / `node_parent`
  (`mt_sync_scan_cell`, [MtSync.gml:664](mod/mt/gml/MtSync.gml:664); the
  baseline at `:541`), so placing or picking up a rug or a path is never
  sent. The morning snapshot carries the host's rugs (the game's
  serializer includes them, `Grid.gml:1298`), so a guest's paths vanish
  the next morning together with the items it spent, a host's paths reach
  guests only then, and a guest who picks up the host's path keeps the
  item while the path comes back the next morning (a duplicate). The
  rig's world digest (`mt_sync_digest`, `MtDev.gml`) compares
  `node_object_id` only, so no scenario can see it. **Fix:** scan the rug
  layer too, with its own keys (for example `r` + root), sending the rug's
  serialized object in `wo` with a flag and applying it with
  `load_objects` (which writes rugs through `write_furniture_to_location`)
  and removals with `erase_rug_node` (`GridUtils.gml:109`); add the rug
  layer to `mt_sync_digest`. **Test first:** `sync` scenario: each side
  puts a `color_paving_stone_v01` on a free farm cell; within 5 s both
  games must have both, and after a night both must still be there.
  **Probe (2026-12-08, rig, `probe_rug`):** the guest writes
  `color_paving_stone_v01` at farm cell (108, 106): the guest has it, the
  host has nothing after 6 s; after the night neither has it. (The host's
  own write at (104, 106) was refused by the game in that spot, so the
  host-to-guest direction was not probed; the code path is the same.)
- **X62 (two interiors of the same kind; confirmed).** Buildings of one
  kind and size share a location id (both small coops are `small_coop`,
  `object_prototypes/building.toml`), and the game's grid code tells the
  current room by location id only: `CURRENT_LOCATION_ID` is
  `GRID.location_id` (`RoomService/RoomServiceUtils.gml:2`). In single
  player nothing writes to an interior the player is not in, so that never
  mattered. The mod does: a change for coop B (grid ref with B's
  `dyn_index`) applied while this player stands in coop A then
  (a) creates a renderer in A's room for B's object, because `write_node`
  initialises one whenever `self.location_id == CURRENT_LOCATION_ID`
  (`Grid.gml:208-214`): a phantom of B's object drawn in A; and
  (b) for an update to a storage object, takes the "drop it here" branch of
  the erase (`GridUtils.gml:287-305`, same test) and calls
  `drop_item_to_ground` with B's node's renderer, which does not exist: the
  game throws ("bad object `undefined`") **after** draining the chest, the
  mod catches it ([MtSync.gml:1014](mod/mt/gml/MtSync.gml:1014)), and the
  new version is never loaded. B's chest is now empty on that game. When
  that game is the host, the empty chest is what it saves and sends the
  next morning. If B's node has a phantom renderer from (a), the old
  contents are instead dropped on A's floor (X57, in the wrong room).
  Coops and barns have storage (the auto-feeder, storage chests), so one
  player collecting in one coop while another fills the other coop's feeder
  is enough. **Fix:** when applying to a grid that is not `GRID` but has
  `GRID.location_id`, make the game see it as another room: apply it with
  `GRID` swapped for a stand-in whose `location_id` differs for the
  duration of the call (and back in a `finally`-style block), or do the
  inventory and node updates without the game's write/erase for that
  case. X57's fix (no erase for an update) removes the throw but not the
  phantom. **Test first:** `sync` scenario with two small coops (the
  probe's `build` step twice before connecting): the guest in coop B puts a
  chest, adds 5, the host enters coop A, the guest adds 3; the host must
  have 8 in B's chest, nothing in A's room, and no warning in its log.
  **Probe (2026-12-08, rig, `probe_coop`):** two `SmallCoop`s (interiors 0
  and 1). Guest in coop 1 puts a chest at (2, 2) and adds 5: host (on the
  farm) has 5. Host enters coop 0; guest adds 3: the host's copy of the
  chest holds **0** (guest 8) and the host's log says `could not apply a
  world change (wo): "bad object `undefined`"`. Guest adds 2: the host now
  has 10 (the chest was empty, so nothing to drop and no throw), and B's
  chest node on the host has a live renderer, drawn in coop 0. Had the
  guest added nothing more, the host would have saved the empty chest.

Also read in this pass, nothing new: the rest of `MtPlayers.gml` (ghost
playback; shadow casters are cleared by the game on every room change and
compacted every 600 frames, so ghosts do not leak them), `MtUi.gml`,
`MtMenu.gml` (control file, link check), `MtIpc.gml` (pump and flush),
`MtBoot.gml` (`mt_tick` isolation), `blob.rs` (per-peer 64 MB cap, bounded
inflate), `install.rs` (quoting of service files), `lan.rs`, `hub.rs`. The
museum reward code was compared with the game's `donate_item_to_museum`
(`assets/gml/scripts/Museum.gml:112`): same set and reward rule.
`tools/check.sh versions gml`: versions agree (1.6.1), lint 0 findings, the
scripts compile.
Later in this pass, also without new findings: `MtIpc.gml` link pairing and
the bridge's cleanup on pairing (`clean_dir`), `paths.rs`, `main.rs`, the
client's handshake and session loop, the friends and join-password screens,
the title join flow (`mt_farm_poll`, `mt_farm_on_info`), `MtMines.gml`,
`MtNet.gml`, the blob send path (the snapshot file is deleted once read), the
runner's install stamp (it covers the installed `assets.zip`, so a manual
`rig.sh install` forces a reinstall), animal products (made overnight by the
host as world items, so DESIGN section 7 holds), placing a blueprint (ordinary
objects, synced; finishing one is X55), the bin sale at the summary (nothing changes gold between
`end_of_day_sequence` and the sale, so the "first change is the bin" rule
holds), and a guest's spend while the host is at its summary (`ARI` still
exists there). Also read: `MtProgress.gml` (museum set rewards, animal
flags, unlocks), `MtWorld.gml` (clock follow, the host's day length is
restored on leave), the snapshot's terrain (the game itself saves soil only
for the farm; greenhouses keep theirs in the building), stacked furniture
(items on a table travel inside the table's `sub_grid_blob`), the Growth
spell (a 6x6 area round the caster, inside the signature radius), the
construction site's objects (furniture, so their removal is sent as `wd`,
which X55 relies on), the release stub `tools/MtDev.release.gml` (it
defines every `mt_dev_*` function the other files call), `blob.rs` file
names, and the release workflow. Compared `mt_sync_apply_snapshot` with
the game's `load_game` grid section (`LoadGame.gml:255-305`): the same
steps, except that the game starts with fresh `STORAGE_NODES`,
`FACTORIES`, forage and dig-site lists (X58). The bin and every chest open
`Menu.Storage`, so the chest lock covers shipping (no quick-ship path).
Other `gamedata` the mod leaves alone: the seal inventories (story quests,
personal by design), `PROPS.world`, the Saturday market stalls (their
unlock is a story requirement, X50), the pet (X50) and lost items (the
mod's item sync covers them).

Checked and found fine in this pass: a guest that faints and sits at its
summary before the host puts items in the bin still gets its half (probe:
400 g, +200 g each). The night gate holds the bed path until `ng`, so the
bin is valued only once both are in.

### Suggested order

0. X57 first (a few lines in `mt_sync_apply_object`: shared chests duplicate
   items in ordinary play), with X62 (same function: changes to a twin
   interior), then X55 if guests build (until fixed, refuse "Build" on guests: a
   few lines), then X22 and X39 (one fix: an announced night stays announced), then X23: X22 loses every player's income on one connection
   blip at night, X23 hides items and opens the double pickup. Both have
   probes ready to turn into scenarios. Then X30 and X33 (gold lost or
   created; probes ready) and X54 (items created; the cheapest fix is to
   refuse "Remove building" on guests), then X27, X28 and X35 (the same reconnect class:
   one rule for "what a guest did while offline" covers X28, X33 and X35; X36 is the same gap while online, and X43, X46, X47 and X52 are the same
   gap for the daycare, animals, house upgrades and decor: decide one rule for guest
   changes to host-owned state that is not on a grid),
   then X56 (a retry list for refused placements) and X61 (scan the rug
   layer: farm paths), and X58 (clear the
   replaced grids' nodes from the game's storage and machine lists), then X59
   (watch every shared chest, not only the current room's), then X24. X31, X32, X34, X48 and X60 are small and can ride along; X49 (one
   README line) can go in at once.
1. X1 (scenario first; decide (a) or (a)+(b) and write the rule into
   `DESIGN.md` section 6).
2. X16, then X10 and X9 (they make the next work safer: X16 first, since
   `live_changes` is what the quick tier relies on for live changes).
3. X3, X2 (measured with the dev overlay), then X4 if `scan_us` says so.
4. X11, X8, X14, X15, X17-X21 as code-only tidiness.
5. X5 and X6 only after a Windows player or a slow-link test shows them.
6. X12: a README line now; the design question for the maintainer.

---

## Fourth pass on 1.6.1 (2026-12-05, branch `fix/1.6.1`)

A further read of the companion and the mod after V1-V16. All fixed:

| What was wrong | Fix | Checked by |
|---|---|---|
| After "wrong password", "session is full" or "version mismatch" the companion waits a day; choosing the same thing again (also with a corrected password) was ignored | any choice in the menu tries again at once | cargo test `asking_again_after_a_refusal_is_tried_again` (failed before) |
| A farm first hosted from inside a solo game had no tag in memory: stopping before a save lost wallet mode, farmhand balances, shared mines and password, and hosting again offered no password | the tag is made when the farm comes online, and kept | `host_first_time_kept` (failed before) |
| "Cannot host" advised on ports for every error, and was not shown again for the same error after hosting had been stopped | advice per kind of error; shown again | `unit_pure_logic` (advice); the repeat is traced by hand, not run |
| The waiting-in-bed popup closed without a word when everyone else left | a notification says why | `night_disconnect` (log line) |
| Removing a friend kept the password remembered for its address | forgotten, unless another friend uses the address | `unit_pure_logic` |
| The panel listed four other players and silently dropped the rest | "and N more" | traced by hand, not run (the rig has two players) |

A second round the same day:

| What was wrong | Fix | Checked by |
|---|---|---|
| "Copy logs" pressed twice: two poll chains, a second request after 3 s, a second ZIP and notice | only the newest press waits | `bug_report` (2 notices before) |
| A cancelled join's timer could carry on polling the next join and halve its timeout | the poll names its join | `join_tab_refresh` (18 polls against 9 without the fix) |
| The report ZIP's entries were dated month 0, day 0 | 1 January 1980 | cargo test `zip_is_readable` |
| README sent players to "Multiplayer > Copy logs"; the button is only in the F9 panel. Uninstall was given as a bare command that is not on PATH | corrected, also in READ-ME-FIRST.txt | read against the code |
| README did not list `smoothing_frames`, `send_interval` and `no_focus_pause` | added to the Settings table | read against `MtBoot.gml` |

The Join tab also rebuilt, losing the selection, whenever a nearby farm's
player count changed. Only the row's text changes now; a farm appearing,
leaving, locking or being renamed still rebuilds (`join_tab_refresh`).

The background companion's log was only rotated when it started, so it grew
without limit on a long run. It now starts again at 5 MB, keeping one older
file (cargo test `a_full_log_starts_again_and_keeps_one_before`).

CI runs on `main` and on pull requests only (`ci.yml`): pushing `fix/1.6.1`
alone runs nothing, so Windows and macOS need a pull request.

Full suite after both rounds (2026-12-05, one job): 91 of 91 scenarios, 404
assertions, 0 failed.

A third round (2026-12-06): V14 again. Three tick steps were still outside a
`try`, so one that threw every frame would have stopped others with it: the
world clock part (money, mines, progress, items and sync ran after it), the
world-entered step and the dev tick (the flush ran after them), and one peer's
ghost (our own pose was sent after it). Each is now isolated. `tick_isolation`
(dev command `tick_throws`) makes the clock and the ghost step throw every
frame and fails without the fix. `tick_isolation_entry` does the same for the
world-entered step but only pins that it is guarded (without the guard a guest
loses one frame). The morning step has no such test. A test
race in `night_disconnect` was also fixed (it read the state snapshot once,
right after the log line), the night tick's morning step was isolated the same
way, and `.gitattributes` makes `Install.bat` CRLF. Full suite on the final
code (`--retries 0`, 2095 s): 91 of 91 scenarios, 403 assertions, 0 failed.
The companion logged with `println!`, which panics when the console is gone (a
closed terminal, a broken pipe); the release profile aborts on a panic, so the
whole program ended at its next log line. The log now ignores console errors.
cargo test `a_closed_console_does_not_stop_the_companion` (fails without the
fix; the old binary exits with SIGABRT).

A peer's in-game hello could set its name and farm to any length (the
companion limits only the first hello): now 32 and 64 characters.
`peer_name_clamped` (stored 500 characters before).

After the two `tick_isolation` scenarios and the `tick_throws` dev hook were
added: 93 of 93 scenarios, 406 assertions, 0 failed (`--retries 0`).
After the logger, name-limit and look-cap changes: 94 of 94 scenarios, 408
assertions, 0 failed (`--retries 0`).

## Third review: 1.6.0 (2026-12-04, commit `1b88fce`, `main`)

A check of the released 1.6.0 on the 8 GB laptop: code reading, the full
suite (twice, once in a shuffled order), repeated runs of the timing-heavy
areas, a message fuzz probe, and throwaway probes for single findings. **No
fixes were made**, and every probe and temporary dev command was removed
again. **V16 is High**: nearby changes of two players can silently swallow
each other, confirmed deterministically, and it is why
`live_during_snapshot` is flaky. Three are Medium, each confirmed by a test:
V6 (bug report vs. bridge temp file), V10 (farm password ignored on a relay)
and V15 (a guest acting in its own morning). The rest are Low. Test-side
problems are T-k to T-n under "Tools and documents".

### Results

| Check | Result |
| --- | --- |
| `tools/check.sh versions gml rust package` | pass: 40 cargo tests (20 unit, 5 cli, 1 lock, 7 refusals, 7 session), lint 0 findings, GML compiles (source and package), versions agree at 1.6.0 |
| `cargo build --release --locked` | pass (the release binary in `target/` was older than the source: rebuild before a rig run, as `AGENTS.md` says) |
| Full rig suite, `gametest.py run --jobs 1 --retries 0` | **86 of 86 passed on the first attempt, 0 skipped, 373 assertions, 1962 s (33 min)**. Slowest: `night_join_during` 63 s, `live_conflict` 61 s, `world_unloadable` 60 s |
| Full suite again, shuffled (`run --shuffle 42 --retries 0`, T-k) | 86 of 86, 2169 s: no state leaking between scenarios |
| `--tag night --tag sync --tag items --retries 0`, 3 rounds (shuffle 101-103) | 28/29, 28/29, 29/29: `live_during_snapshot` failed twice (T-l, caused by V16), and 2 of 6 more single runs failed the same way |
| Fuzz probe (594 broken messages) | V11 confirmed; everything else ignored or caught |
| Probes for V6, V10, V15, V16 | each confirmed (details under the finding) |
| `bad_network`, `reconnect`, `away_and_back`, 3 rounds | 9 of 9 passed |

Memory during the run: two rig games took 2.2 and 2.5 GB, which left about
0.5 GB free; zram swap (7.5 GB, 2.7 GB used) took the rest. The four
three-player scenarios (`peer_guards`, `live_conflict`, `night_join_at_summary`,
`night_join_during`) passed, but they depend on that swap. On an 8 GB machine
without swap they may be killed for lack of memory.

### Read this time

`main.rs`, `install.rs`, `paths.rs`, `lan.rs` (never read line by line
before), `MtMenu.gml`, `MtScreen.gml`, `MtUi.gml`, the join part of
`MtFarm.gml`, `mt_dev_reset`, the hub's per-connection loop; later also
`MtSync.gml`, `MtItems.gml`, `MtNet.gml`, `MtIpc.gml`, `MtWorld.gml`, the
handlers of `MtMoney`, `MtProgress` and `MtMines`, the rest of `MtFarm.gml`,
`bridge.rs`, `report.rs`, `proto.rs` (decoding is panic-free and bounded),
`blob.rs` limits, `hub.rs` admission, `client.rs` run loop, `lib.rs`, both
workflows. Not read: `MtPlayers.gml` beyond its handlers, most of `MtDev.gml`. I also checked
whether S7's problem (a frame read cancelled inside `select!`) exists anywhere
else. It does not: the hub's loop only ends the connection when the other
branch wins, and the client reads in its own task. `mt_dev_reset` clears every
`global.__mt` field that is assigned anywhere, apart from `default_port` and
`hotkey_registered`, which are meant to stay.

### New findings

All sixteen are done on branch `fix/1.6.1` (2026-12-05); the table says what
verified each. The descriptions below are kept as written by the review.
After the last fix: `tools/check.sh versions gml rust package` passed, and
`gametest.py run --jobs 1 --retries 0` passed **89 of 89** on the first
attempt (390 assertions, 36 min). The manual `fuzz_messages` passed too.
Again after U12 and the 1.6.1 version bump: **89 of 89** (391 assertions).

| # | Severity | Problem |
| --- | --- | --- |
| V1 | Low | The relay setting is global, but the README says Host settings are stored with the farm |
| V2 | Low | The LAN listener's list of heard hosts has no size limit |
| V3 | Low | Stale CLI text: `--password` says "Everyone must use the same one" for every command |
| V4 | Low | `uninstall` only removes the default instance's `link.json` |
| V5 | Low | Tidiness: about 35 empty lines left in `MtMenu.gml` from removed functions |
| V6 | **Medium** | The bug-report thread and the bridge share one temp file name: a report pressed mid-session can replace a message batch to the game (session restarts) or be lost |
| V7 | Low | An exception in the snapshot apply outside the per-location `try` is not counted towards N7's three attempts |
| V8 | Low | `items.by_inst` is never cleared during a session |
| V9 | Low (privacy) | The bug-report ZIP holds friends' names and addresses, the relay, and this machine's own IP addresses |
| V10 | **Medium** | Hosting through a relay ignores the farm's password: the relay checks only its own `--password`, so a "locked" farm on an open relay lets anyone in |
| V11 | Low | `md` (mine depth) from any player is taken without an upper bound or integer check, and saved in the host's world |
| V12 | Low (docs, unverified) | Nothing tells a macOS or Windows player that the unsigned companion will be blocked on first start (Gatekeeper, SmartScreen) |
| V13 | Low | A batch that cannot be serialized is dropped whole, without restarting the session (the gap R8 and N6 closed elsewhere) |
| V14 | Low | `mt_tick` has no per-subsystem `try`: one subsystem that throws every frame stops all outgoing messages without any sign |
| V15 | **Medium** | A guest that wakes before the host acts in its own morning, and the host applies those changes to the previous day (confirmed in the game) |
| V16 | **High** | Applying another player's change silently swallows this player's own not-yet-reported changes within 12 cells: the worlds differ until morning (confirmed deterministically; also the cause of the `live_during_snapshot` flake) |

#### Status

| # | Status | Verified by |
| --- | --- | --- |
| V1 | **Done** (README only, the second option). | docs |
| V2 | **Done**: at most 64 heard hosts. | `lan::heard_tests::a_flood_of_ids_is_bounded` |
| V3 | **Done**: help text. | code only |
| V4 | **Done**. | `install::tests::every_instances_status_file_is_removed` |
| V5 | **Done**: empty lines and `last_address` removed; macOS path added. | GML compile, full suite |
| V6 | **Done**: one temp file per destination. | `bridge::tests::concurrent_writes_do_not_mix` (failed before) |
| V7 | **Done**: `try_get`, and a thrown apply counts towards the three attempts. | `world_apply_throws` |
| V8 | **Done**. | code only |
| V9 | **Done**: addresses masked in the copied config files; the notice and README say the logs still name them. | `report::tests::addresses_are_masked`, `bug_report` |
| V10 | **Done**: a relay without a password enforces the farm's. With one, the farm's must match (a guest sends only one password) and the refusal says so. No frame change. | `refusals.rs` `a_relay_enforces_the_farms_password` and `a_relays_own_password_is_named_when_a_host_misses_it` (both failed before) |
| V11 | **Done**: whole numbers up to the game's floor count, in `md` and the snapshot; whole gold amounts in `gd`/`gr`. No step limit: a newcomer must take the host's depth at once. | `fuzz_messages` (manual), `progress_mine_depth` |
| V12 | **Done, unverified**: README and READ-ME-FIRST steps; the macOS copy drops the quarantine mark. Needs a Mac and a Windows player. | docs and code only |
| V13 | **Done**: only the bad message is dropped and named. | code only |
| V14 | **Done**: each tick step has its own `try`; the flush always runs. | code only, full suite |
| V15 | **Done**: both halves. | `night_guest_acts_early` (failed before) |
| V16 | **Done**: only what the apply altered is re-read. | `live_change_next_to_remote` (failed before), `live_during_snapshot` 10 of 10 |

#### Details

- **V1.** `mt_host_set_relay` writes `mt_config().relay` (the mod's config),
  not the farm's host tag ([MtScreen.gml:438](mod/mt/gml/MtScreen.gml:438)). The
  README's Play step lists relay among the Host settings and says "the settings
  are stored with that farm" ([README.md:57](README.md:57)). So a relay set
  for one farm also applies to every other farm. **Fix:** either store `relay`
  in the host tag like `password` and `mines`, or say in the README (and on the
  button) that the relay applies to every farm. The second is enough.
- **V2.** `lan::listen` keeps every beacon id it hears for 4 s and only
  truncates the list it publishes to 8 ([lan.rs:80](companion/src/lan.rs:80)).
  If someone on the LAN floods it with random ids, the map grows without
  limit. **Fix:** skip new ids once the map holds about 64 entries.
- **V3.** The global `--password` (and `MISTRIA_TOGETHER_PASSWORD`) is only
  meaningful for `relay` now, but its help still reads like the pre-1.4
  session password ([main.rs:28](companion/src/main.rs:28)). The daemon
  also starts with it until the first `control.json` replaces it, which does
  no harm. **Fix:** move it to the `Relay` subcommand, or change the help to
  "Relay password".
- **V4.** `install::uninstall` removes `link.json` from `ipc/` only, not from
  `ipc_<instance>/` ([install.rs:450](companion/src/install.rs:450)). Instances
  are a rig and developer feature, so players never hit this. Code only.
- **V5.** [MtMenu.gml](mod/mt/gml/MtMenu.gml) lines 114-128, 177-180, 229-231
  and 274-277 are empty. Also: the config key `last_address` is written
  ([MtMenu.gml:60](mod/mt/gml/MtMenu.gml:60)) but nothing reads it since
  the Join box went away in the UI rework. It only keeps an address on disk
  (and in bug reports, V9): drop it from `mt_config` and the README table.
  The README's settings path lists Windows and Linux only; add macOS
  (`~/Library/Application Support/FieldsOfMistria`, as in `paths.rs`).
- **V6 (Medium, confirmed by a test).** `write_atomic` always writes to
  `<ipc>/link.tmp` and then renames it ([bridge.rs:219](companion/src/bridge.rs:219)).
  The bridge thread uses it for `link.json` (every 250 ms) and for every
  `l_*.json` batch to the game (up to every 8 ms). `write_report_for_game`
  runs on **another thread** (`std::thread::spawn`, [bridge.rs:561](companion/src/bridge.rs:561))
  and uses it for `report.json` ([bridge.rs:754](companion/src/bridge.rs:754)). When the two
  overlap, one side renames the other's content:
  - a batch `l_N.json` holds the report text. The game cannot read it, so
    (since R8) it restarts the session, or, if the report's rename wins, the
    batch is missing and the game waits for it;
  - `report.json` holds `link.json` or batch text, or is never written. The
    game then says "Could not write the report" or "The companion did not
    answer".

  The window is short (one write and one rename), so this is rare per press.
  But "Copy logs" is pressed exactly when something is wrong, mid-session.
  **Proof:** a throwaway unit test (since removed) with two threads, one
  writing `report.json` and one writing 3000 numbered batches through
  `write_atomic` in the same folder. It failed on 3 of 3 runs, with 4 to 7
  wrong or missing files on each side. **Fix:** a temp name per destination
  (`<name>.tmp`), and `clean_dir` removes `*.tmp`. Or send the report answer
  through the bridge thread (a channel) instead of writing from the report
  thread. **Test first:** keep that two-thread test as
  `bridge::tests::concurrent_writes_do_not_mix` (it fails today).
- **V7.** In `mt_sync_apply_snapshot`, only the per-location loads are inside
  a `try`. The rest runs outside it, and an exception there is caught by
  `mt_sync_try_apply_pending` ([MtSync.gml:492](mod/mt/gml/MtSync.gml:492)),
  which asks for the world again without raising `apply_failures`. The rest
  is: the interior loop, the header, and the room re-entry, where
  `DYNAMIC_GRIDS.get(_dyn_index)` asserts its index is in range
  ([MtSync.gml:371](mod/mt/gml/MtSync.gml:371)). If the guest stands in an
  interior whose index the host's world does not have, this can fail the same
  way every time: the endless re-download N7 was meant to stop, on a world
  that is already half replaced. **Fix:** use `DYNAMIC_GRIDS.try_get`, and
  count an exception from the apply like a failed location. Not reproduced;
  `assert` was not found in the extracted scripts, so whether it throws in
  the shipped build is unchecked.
- **V8.** `mt_items_on_new_day` clears `live`, `meta` and `tracked`, but
  `by_inst` (instance id → gid) only grows until the session resets. It holds
  one short string per item ever dropped, so a long session wastes a little
  memory. Clear it with the others.
- **V9.** `report::write` strips every `*password*` key (R1) but copies the
  rest of `mistria_together.json` and `link.json` ([report.rs:180](companion/src/report.rs:180)).
  That means `friends[].name/address`, `last_address`, `relay`, `link.json`'s
  `hosts` (this machine's Tailscale and LAN IP) and `lan` (nearby hosts and
  their IPs). The mod and companion logs also name every address joined. The
  player is told to attach the ZIP to a bug report, which is usually public.
  No password is logged anywhere (grepped). **Fix:** in the copied config,
  replace `friends[].address`, `last_address`, `relay`, `hosts` and
  `lan[].addr` with a placeholder (keep the friend count). At least, say "it
  contains your friends' addresses" in the notice and the README, next to
  "no saves and no password". Masking addresses inside the logs is optional.
  **Test:** extend `report::tests` with a config holding a friend address.
- **V10 (Medium).** With Relay set in Host settings, the host's companion
  connects to the relay's hub as host and sends the farm password in its
  `Hello` ([client.rs:286](companion/src/client.rs:286)). The relay's hub was
  started with `HubConfig { password: cli.password }` ([main.rs:110](companion/src/main.rs:110)),
  and `admit` checks only that ([hub.rs:491](companion/src/hub.rs:491)). So:
  - relay without `--password`, farm with a password: every guest is let in
    without one, and `query` reports the farm as not locked. The host set a
    password and believes the farm is locked;
  - relay with `--password P`, farm with password X ≠ P: the **host** is
    refused with "wrong password", and the popup does not say it is the
    relay's password;
  - anyone who has the relay's password can register as host while the real
    host is away (`host_key` is `None` on a relay). The farm's guests retry
    every 3 s and would join that host. They are trusted players, but say so.

  **Fix (choose):** (a) the host's hub password becomes per session on the
  relay: the relay stores the host's `Hello.password` as that session's
  password and checks guests against it (the relay's own `--password` stays
  an extra gate for connecting at all). Or (b) Host settings refuses a farm
  password together with a relay and says the relay's password is the one
  that counts (README too). (a) matches what players expect. **Test first:**
  a `session.rs` test: a relay without a password, a host with password
  "x" through it, a guest with no password must be refused. **Confirmed:**
  that test, written as a throwaway copy of
  `host_through_a_relay_from_control_json` with `"password": "secret"` in the
  host's control, failed with the guest welcomed into the session.
- **V11.** `mt_progress_apply_depth` sets `MAXIMUM_REACHED_DUNGEON_LEVEL` to
  any number larger than the current one ([MtProgress.gml:80](mod/mt/gml/MtProgress.gml:80)),
  whoever sends it. It is saved (`maximum_mines_level`) and used by the game's
  `ElevatorMenu` (`max_level = MAXIMUM_REACHED_DUNGEON_LEVEL + 1`) and the
  blacksmith. One buggy or modified message (`l: 1e12`, or `2.5`) changes
  the host's save for good, the same class of problem as R6. **Fix:** accept
  only whole numbers up to the game's deepest floor (the debug new game uses
  100; read the real number from the dungeon data), and step by at most a few
  floors at a time, the way the runner reports them. The snapshot's
  `max_dungeon` goes through the same check. `gd` and `gr` likewise accept
  fractional gold (`a: 0.5`): check `a == floor(a)` too. **Confirmed in the
  game** by the fuzz probe below: the host's deepest floor went from 0 to
  1000000000000.

- **V12 (unverified: no Mac or Windows here).** The release builds are not
  signed ([release.yml](.github/workflows/release.yml)). On macOS a binary
  unpacked from a downloaded `.tar.gz` carries the quarantine attribute, and
  recent macOS refuses to run an unsigned one ("cannot be verified"; on 15+
  the way out is System Settings > Privacy & Security > Open Anyway).
  `copy_self` uses `std::fs::copy`, which on macOS copies extended attributes
  as well, so the LaunchAgent copy may be quarantined too and fail to start
  at login without any message. On Windows, SmartScreen stops `Install.bat`'s
  exe the first time ("More info > Run anyway"). README and `READ-ME-FIRST.txt`
  say nothing about either. **Do:** add the steps to both files. On macOS,
  have `install` remove `com.apple.quarantine` from the copied binary
  (`xattr -d`), and ask a Mac player to confirm. This goes with N6 and T-h
  (Windows and macOS have not been play-tested).

- **V13.** `mt_ipc_flush` drops every queued message when `json_stringify`
  throws ([MtIpc.gml:211](mod/mt/gml/MtIpc.gml:211)), for example on one
  message that by mistake holds a method or an instance reference
  (`AGENTS.md` names that crash). The reliable messages of that frame are gone
  and the session goes on with a gap. **Fix:** stringify message by message,
  drop and warn about only the bad one (naming its `t`), or call
  `mt_ipc_new_identity` like the write-failure path. Code only; no known
  message triggers it today.

- **V14.** `mt_tick` ([MtBoot.gml:159](mod/mt/gml/MtBoot.gml:159)) calls
  every subsystem in a row with no `try` of its own: pump, farm ticks,
  players, world (money, mines, progress, items, sync scan and snapshot
  apply), night, then `mt_ipc_flush`. MMAPI catches an exception around the
  whole call (`mmapi.gml`: "every call into mod-supplied code sits in a plain
  try/catch"). So one subsystem that throws every frame, for example the
  sync scan on a grid it does not expect, skips `mt_ipc_flush` every frame.
  Nothing more is sent, while `game.json` (written in the pump) keeps the
  session looking alive, and the players see each other freeze with no
  message. **Fix:** wrap each subsystem call in `try/catch` with
  `mmapi_warn_rate_limited` (rule 7 in `AGENTS.md`, applied to the tick), and
  call `mt_ipc_flush` whatever happened before it. Code only; no known
  trigger.

- **V15 (Medium, confirmed in the game).** After `ng` each player finishes
  its own summary. A guest that finishes first wakes in **its own simulated
  morning** while the host still sits at its summary, before its `new_day`.
  "Waiting for the host's morning..." stops coming back after three
  dismissals (`mt_night_tick_morning`, on purpose, so it can never trap
  anyone), and `mt_sync_scan` keeps running because `adopted` stays true. The
  guest's world changes then go to the host, which applies them to
  **yesterday's** world; its own `new_day` runs over them afterwards. This
  breaks `DESIGN.md` section 5 ("a farmhand's own overnight simulation never
  decides what the world looks like in the morning ... adopt it before they
  can act"). **Probe** (`probe_guest_morning_early`, throwaway; it needed two
  temporary dev commands, `popup_close` and `farm_cell`, which reads
  `GRIDS[farm]` while the host has no world loaded). Both sleep; only the
  guest taps through its summary; the guest dismisses the popup for 10 s,
  goes to the farm, tills and waters one block:

  | When | Host | Guest |
  | --- | --- | --- |
  | before the night | grass, dry | grass, dry |
  | guest tilled + watered in its own morning | (still at summary) | tilled, wet |
  | 2 s later, host still at summary | **tilled, wet** (applied to yesterday) | tilled, wet |
  | after the host's morning | tilled, dry | tilled, dry |

  The guest's watering for the new day is lost (the host's `new_day` dried
  it), and the tilling happened "yesterday". Planting, harvesting or chopping
  in that window behave the same way: a crop planted then grows one day in the
  host's `new_day`. A harvest takes yesterday's crop, and the guest keeps the
  item. **Fix (both):** (1) the guest does not publish world changes while
  `night.morning` is pending (it is between its own `new_day` and the host's
  morning snapshot). Hold them, or better, freeze its scan baseline until
  the snapshot. (2) The host drops `wo`/`wd`/`wt` that arrive between `ng`
  and its own `new_day`, answering with its own version like a stale change.
  **Scenario:** keep the probe as `night_guest_acts_early` with the two dev
  commands. Expected after the fix: the host's cell is untouched until its
  morning, and both agree afterwards.

- **V16 (High, confirmed deterministically in the game).** Applying a
  change from another player re-baselines a whole block of the receiver's
  private copy: `mt_sync_apply_object` and `mt_sync_apply_delete` call
  `mt_sync_rebaseline_rect(_grid, x - 1, y - 1, x + 12, y + 12)`
  ([MtSync.gml:815](mod/mt/gml/MtSync.gml:815), [:835](mod/mt/gml/MtSync.gml:835)).
  That copies the **current** state of all 14×14 cells into the baseline,
  including a change this player made there that the scan has not reported
  yet. The scan then never sees it: it is never sent, and the worlds differ
  until the next morning's snapshot. The window is the time until the scan
  reaches the cell: up to 4 frames next to the player, and a whole sweep
  (several seconds on the 276×206 farm, at 600 cells per frame) elsewhere.
  It affects any two players working within about 12 cells of each other,
  which is the normal case in co-op (clearing the farm together). It also
  works the other way round: the **host's** own unreported change near a
  guest's change is swallowed, and no guest ever gets it.
  **Proof:** a throwaway scenario with a temporary dev command
  `erase_then_remote`. In one frame on the guest it erases its own branch at
  (104,90), then applies a remote `wd` for the branch at (102,86) through
  `mt_sync_apply_change`. Twice out of twice: `sync.sent` stayed 0, the guest
  no longer had the branch, the host still did. It is also the cause of
  T-l. **Fix:** before applying a remote change, scan the rectangle the
  apply will re-baseline (`mt_sync_scan_cell` for each cell, so pending
  local changes are published first), then apply. Or re-baseline only the
  cells the apply actually changed: compare each cell with its state just
  before the apply. Soil (`mt_sync_apply_terrain`) re-baselines only its own
  2×2 block, which is the conflict case the host's order already handles.
  **Scenario:** keep the probe as `live_change_next_to_remote` with the dev
  command (both directions: guest-local and host-local). Then rerun
  `live_during_snapshot` ten times; all should pass.

### Fuzz probe of the message handlers (2026-12-04)

A throwaway three-player scenario (`probe_fuzz_messages`, not committed;
recreate it from this description). One guest sent 594 broken messages
through `send_raw`, to everybody and to the host. Every type in the message
table plus an unknown one was sent with no fields, then with every field set
to a string, -1, 10^12, `[]`, `{}`, a nested array, null and 0.5. Result:
both other games stayed online and in the world, nobody's gold changed
(separate wallet), and the worlds stayed equal (130 entries). Only two
handlers logged anything (`an` without `i`, `id` without `gid`), and both
were caught. The one real effect was V11. Worth keeping as a scenario once
V11 is fixed (tag `spike` or a new `fuzz` tag; it takes about 2 minutes).

### Still open from before (unchanged)

T-j steps 6 and 7, T-e, a Windows player's logs (N6), late-game snapshot
sizes (N10), U12, a real internet test (only `bad_network` so far), and
`MtDev.gml` read in part only. The passwords in clear on the wire and on disk
are documented in the README (lines 39-40). Note that a LAN beacon can be
spoofed, but a remembered password is sent only to the exact address it was
saved for.

### Tools and documents

- **T-k. **Done** (committed).** `gametest.py run --shuffle SEED`
  runs the scenarios in a random order within each group of warm games.
  Normally the order is always alphabetical, so state that one scenario
  leaves for the next is only ever tested against one neighbour. Use it now
  and then for a full run; pass the seed again to repeat an order. First use:
  `run --shuffle 42 --retries 0` **passed 86 of 86** (373 assertions,
  2169 s), so no leaked state was found.
- **T-l. Done** (V16; `erase` and `hit` find objects by their root).
  **`live_during_snapshot` is flaky because of V16 (a mod bug, not the
  test).** It failed in 2 of 3 focused runs (`--tag night --tag sync --tag
  items`, `--retries 0`) and in 2 of 6 single runs, always with "p2: timed
  out after 10s waiting for the guest reports its removal". The host removes
  the branch at (104,90) and the guest removes the one at (106,94) right
  after; when the host's `wd` reaches the guest before its scan has seen its
  own removal, V16 swallows it. The suite's full runs passed it only by
  timing. Fix V16, and the scenario should pass every time. A smaller,
  separate point: the dev commands `erase` and `hit` use
  `node_index_for_cell` on the object's top-left cell, which for trees is not
  part of the object ([MtDev.gml:955](mod/mt/gml/MtDev.gml:955)). Use
  `mt_sync_find_by_root` as `sig` and `mine_break` do, and throw when nothing
  is there.
- **T-m. Done** (tried with a leftover companion: the runner refused, `stop`
  removed it). **`rig.sh stop` leaves the rig's companions running.** It kills the
  games and the rig's gamescopes ([rig.sh:74](tools/rig.sh:74)), not the
  `mistria-together daemon --data-dir <rig>/pN/...` processes. After a run is
  killed (Ctrl+C, a timeout, an agent stopping it), those companions keep
  their folder locks. Every later scenario then fails at `connect()` with
  "p2: timed out after 90s waiting for guest online with the host's world",
  `--cold` too, and nothing says why. Happened twice in this review. **Fix:**
  `stop` also kills companions whose `--data-dir` is under `$RIG`, and the
  runner checks at start that no rig companion is running and names it if
  one is.
- **T-n. Done** (code only: `Daemon` guard in `cli.rs`). **A failing CLI test
  leaks a background companion for ever.**
  `cli.rs` `each_instance_has_its_own_log` (and the other tests that
  `spawn()` a daemon) kill their children only at the end of the test
  ([cli.rs:81](companion/tests/cli.rs:81)). If `wait_for` panics first (its
  10 s limit on a busy machine), the child runs on. Found here: a
  `target/debug/mistria-together daemon --data-dir /tmp/.tmpJQiKkb/data
  --instance a` that had been running for **one day**, with its temp folder
  long gone (killed in this review). **Fix:** hold each `Child` in a guard
  whose `Drop` kills and waits, so a panic cleans up too.
- **D-e. Done.** `AGENTS.md` "Reading the game's scripts" uses the Steam install
  (`~/.local/share/Steam/.../assets.bak.zip`). On this laptop the game exists
  only inside the rig
  (`~/.local/state/mistria-together-rig/home/.local/share/Steam/steamapps/common/Fields of Mistria/assets.bak.zip`).
  Mention both paths. The archive's files are read-only once extracted:
  `chmod -R u+rwX` the copy before grepping it.

### Suggested order

All done (see "Status" above). No game message or companion frame changed, so
`MT_PROTO` and `WIRE_VERSION` stay. What is left for the maintainer:

- `fix/1.6.1` is merged into `main` and pushed (2026-12-07); all other
  branches were deleted. Left: check CI on `main`, then tag `v1.6.1` (the
  version strings already say 1.6.1; release checklist in `AGENTS.md`).
- Ask a Mac and a Windows player about V12.
- The older list under "Still open from before":
  - **U12 done**: the waiting popup says "N of M ready" and updates in place
    (`night_one_waits`, failed before; looked at in a screenshot).
  - **T-j step 6 done as far as is safe**: waits for a file or an item are real
    waits now. The sleeps left are mostly "nothing must happen" windows;
    shortening them would let a late arrival pass.
  - **T-j step 7 not needed**: a reused host's new game takes about 2 s, so a
    farm fixture would save next to nothing.
  - **N10 measured, synthetically**: with 3184 fences added and 12302 watered
    soil blocks the world was 1413 KB raw, 99 KB packed (limit 64 MB); the host
    built it in 0.6 s, the guest applied it in 0.9 s. A real late-game save
    (many full chests) is still unmeasured.
  - **T-e not done**: needs a GML interpreter; `unit_pure_logic` covers it in
    the rig.
  - A Windows player's logs (N6), V12 on a Mac and Windows, and a real internet
    test need people or machines this one does not have.

---

## 1.6.0 fix pass (2026-12-03, released as `v1.6.0`)

R1 to R10 of the review below are done, and fourteen new findings (S1 to S14).

Last full rig run (after S1-S14): **86 of 86 scenarios passed on the first
attempt**, in 33 minutes on an 8 GB laptop with one job. CI passed on Linux,
Windows and macOS for the same code.

| # | Status | Verified by |
| --- | --- | --- |
| R1 | **Done** | `report::tests::remembered_join_passwords_are_removed` (failed before), `bug_report` |
| R2 | **Done**: after applying a snapshot the guest sends `wa { ws }` and the host resends newer changes (`MT_PROTO` 13) | `live_during_snapshot` (failed before) |
| R3 | **Done** as suggested; a first report overtaken by the switch joins the pool | `wallet_untouched_farmhand` (failed before) |
| R4 | **Done** differently: the hub's queue cap is now the 64 MB transfer limit plus 32 MB, so the transfer limit decides | compile-time assert, cargo tests |
| R5 | **Done** | `peer_faults` (failed before) |
| R6 | **Done** | `peer_guards` (failed before for `ix`; the other types are code only) |
| R7 | **Done**: refused only when the other connection is another game process (`hi.run`) | `peer_guards`, including the reconnect case |
| R8 | **Done** | `peer_faults` |
| R9 | **Done** | `peer_guards` |
| R10 | **Done** except the numbers at the end of this file, replaced by the table above | code only; `tools/check-gml.sh` on source and package |
| S1 | **Done**: the wallet mode, ledger, queued switch, mines switch and password of one farm carried over into a New Game started in the same run | `farm_state_stays_with_farm` (failed before) |
| S2 | **Done**: the companion skipped an unreadable batch from the game; it now restarts the session (the other direction of R8) | `bridge::tests::an_unreadable_batch_from_the_game_restarts_the_session` (failed before) |
| S3 | **Done**: `uninstall` left `link.json` in a `--data-dir` game folder | code only |
| S4 | **Done**: a farm that failed to load for hosting left the companion in host mode | code only |
| S5 | **Done**: a chest permission arriving after the player left the room opened the chest from there | `chest_answer_late` (failed before) |
| S6 | **Done**: password guesses could be piled up on a relay; waiting guesses now count against the 64 stranger slots | `refusals.rs` `parallel_password_guesses_are_limited` (failed before) |
| S7 | **Done**, the most serious find: the client read frames inside its `select!` loop, so its timer or a game message could drop a half-read frame and end the connection. It shows over a real network, not on one machine. 1.5.0 and earlier releases likely have it | `session.rs` `a_frame_arriving_in_pieces_is_not_lost` (failed before); in the game, `bad_network` (with the fix taken out, the guest lost the connection again and again and never got the farm) |
| S8 | **Done**: the background companion ignored SIGTERM (`systemctl stop`, logout, `pkill`), leaving `link.json` behind | `cli.rs` `a_stopped_daemon_removes_its_status_file` (failed before) |
| S9 | **Done**: a second companion start moved the running one's log away before it was refused | `cli.rs` `a_second_daemon_keeps_the_running_ones_log` (failed before) |
| S10 | **Done**: a killed or crashed companion left `link.json`, and the Multiplayer button opened the screen as if it were running. On the title screen it now opens about half a second after the press | `menu_helper_gone` (failed before), `menu` and `smoke` areas 9/9 |
| S11 | **Done**: a companion killed while writing a received file left `blob_<n>.tmp` (up to 64 MB) for ever | `bridge::tests::leftovers_of_an_earlier_run_are_removed` (failed before) |
| S12 | **Done**, caused by S8: a reinstall without systemd could start the new companion before the old one had gone, leaving none running | `cli.rs` `a_new_daemon_takes_over_from_one_that_is_stopping` (failed before) |
| S13 | **Done**: companions for two games on one computer (`--instance`) shared one log, so the second wrote nothing and, since S12, started 3 s late | `cli.rs` `each_instance_has_its_own_log` (failed before), `report::tests::every_instances_log_is_reported` |
| S14 | **Done**, caused by S10: leaving the world during the half-second helper check left the Multiplayer button dead until a restart | `menu_check_dropped` (failed before) |

**Test speed (T-j step 5 done, step 6 partly).** Games are reused between
scenarios; `gametest.py run` takes `--changed`, `--failed`, `--tag`, `--list`;
`tools/check.sh` runs the no-game checks in parts (`AGENTS.md`).

**Still open**
- Rig memory: each game takes 2 to 3 GB. Close large programs for a full run
  on an 8 GB machine.
- Released as `v1.6.0`. Everyone must
  update (`MT_PROTO` 13).
- T-j: more of the fixed sleeps in scenarios; a prepared farm fixture (step 7).
  Reset after a finished night sometimes does not reach the title; the runner
  boots a new game then (about 20 s lost).
- T-e (GML probe runner): MOMI's `momi-gml-check` only compiles (`files`,
  `unit`), so running GML outside the game would need an interpreter. Use
  `tools/gametest.py run unit_pure_logic` meanwhile.
- A Windows player's logs for N6, late-game snapshot sizes (N10), the static
  bed-wait text (U12).
- Nothing has been tried over a real internet connection. `bad_network` stands
  in for one: delay, small pieces, about 170 KB/s, no UDP, no packet loss.
- Only partly reviewed this pass: `MtDev.gml` (test builds only).

---

## Second review: 1.5.0 (2026-12-02, commit `acb5ae2`)

Everything below this section is the 1.3.0 review and its fix pass. This
section checks whether those fixes are really in the code and lists what is
new (R findings). Work the R findings in the order of the table.

### How it was done

- Ran the project checks (table below). **The game rig was not run** in this
  review; the "Game rig run" at the end of this file is the fix pass's run.
- Read in full: `MtMoney`, `MtFarm`, `MtNet`, `MtIpc`, `MtWorld`, `MtMines`
  (head), the snapshot and live-change parts of `MtSync`, the Host settings part
  of `MtScreen`, the message handlers of `MtNight`, `MtItems`, `MtProgress`,
  the ghost code in `MtPlayers`; `blob.rs`, `hub.rs`, the session loop of
  `client.rs`, `report.rs`, `tools/package-mod.sh`, both workflows.
- **Not read:** `install.rs`, `paths.rs`, `bridge.rs` (apart from a grep),
  `lan.rs` (apart from the beacon port), `MtUi.gml`, `MtDev.gml`, most of
  `MtScreen`/`MtMenu`, `MtItems` outside the message handler, the scenarios.

| Check | Result |
| --- | --- |
| `cargo fmt --all -- --check` | pass |
| `cargo clippy --workspace --all-targets --all-features -- -D warnings` | pass |
| `cargo test --workspace --all-features --locked` | pass, 30 tests (16 unit, 1 cli, 1 lock, 6 refusals, 6 session) |
| `python3 tools/lint-gml.py` | pass, 0 findings in 16 files |
| `tools/check-versions.sh` | pass, all three are 1.5.0 |
| `tools/package-mod.sh` + `tools/check-gml.sh` on the package | pass; the ZIP's `mt/gml/MtDev.gml` is byte-identical to the 420-byte stub |

### Are the 1.3.0 findings really fixed?

| Item | Verdict |
| --- | --- |
| N1 gold ledger | **Fixed** as described: `personal` is gone (only the 1.3 migration strip in `mt_farm_save_apply` is left), the ledger lives in the host tag, switches walk the whole ledger. **Gap:** a farmhand that never changes its gold is never entered in the ledger (R3). |
| N2 release ZIP | **Fixed and verified** (ran `package-mod.sh`; CI and release both run it). |
| N3 concurrent transfers | **Fixed**: one sender task per connection (`client.rs:526`), assembler keyed by `(peer, id)` with up to 3 open per peer; cargo test passes. |
| N4 mines list | **Fixed**: `mt_mines_host_make` tests the host's switch; `mt_world_on_peer_joined` builds a missing list. |
| N5 host gone | **Fixed** in code (`mt_farm_tick_offline`). |
| N6 IPC writes | **Fixed** (files checked on disk, delete-then-rename, new identity after 60 failures). Windows still unverified. The read side has a similar silent gap (R8). |
| N7 unloadable world | **Fixed** (`apply_failures >= 3` → `gave_up` → notice). |
| N8 adopt over another tag | **Fixed** (`_adopting` in `mt_farm_save_apply`). |
| N9 unpack off the loop | **Fixed** (`spawn_blocking` in the unpacker task, files handed over in order). |
| N10 size limits | **Partly**: the sender refuses > 64 MB raw, but the hub drops a guest whose queue passes 32 MB, so the real limit is lower (R4). |
| N11 ghosts | **Partly**: `a`/`m` are range-checked, but draw errors never reach 60 (R5). |
| N12 `mt_sync_enabled` | **Fixed** (no references left). |
| N13 untagged twins | **Fixed** as narrowed (5 s window after a room entry or scene end). |
| N14 full session text | **Fixed**. |
| N16 / N17 | N17 **fixed** (`info_nonce` checked in `mt_farm_poll`). N16 not re-read (`lan.rs`). |
| W1 version plan | **Done** (`AGENTS.md`). |
| W2 bug-report ZIP | **Done, but it leaks the saved join passwords** (R1). |
| W3 backup pruning | **Done** in code. |
| W6 terminal host/join removed | **Done**, but the pointer text names a menu that no longer exists (R10). |
| T-a, T-g | **Done** (`animals_care` runs; release has `gml-compile` and `lipo`). |
| T-e, T-h, T-j 5–7 | Still open, as stated. |

### New findings

| # | Severity | Problem |
| --- | --- | --- |
| R1 | High | The bug-report ZIP contains every saved join password in clear text |
| R2 | High | Live changes made while a snapshot is on its way are lost on the guest (first join and every morning) |
| R3 | Medium | A farmhand whose gold never changes is missing from the ledger: its gold is destroyed on a switch to shared, and after a switch back it is stuck in shared mode |
| R4 | Low | The hub's 32 MB queue cap, not the 64 MB transfer limit, decides how big a world can be |
| R5 | Low | A ghost whose `draw` throws every frame is never removed |
| R6 | Low | Several host-only messages are accepted from any player |
| R7 | Low | The same farmhand in two games at once is not refused |
| R8 | Low | An unreadable inbound IPC batch is skipped without restarting the session |
| R9 | Low | `peer_fhid` is not cleared when a player leaves |
| R10 | Low | Small leftovers: stale CLI text, dev code in shipped files, stale numbers in this file |

#### R1. The bug report leaks saved passwords (High)

`report::strip_passwords` ([report.rs:91](companion/src/report.rs:91)) only
removes keys named exactly `password`. Since the UI rework, the mod's config
keeps passwords per address under `join_passwords: { "<addr>": "<password>" }`
([MtBoot.gml:100](mod/mt/gml/MtBoot.gml:100),
[MtScreen.gml:291](mod/mt/gml/MtScreen.gml:291)). `report::write` copies
`mistria_together.json` through `strip_passwords`, so every remembered password
ends up in the ZIP the player is told to attach to a public bug report. Checked
in the rig's config files: the key is there. The `bug_report` scenario still
plants the old top-level `password` key, so it passes.

**Fix:** drop any key whose name contains `password` (covers `join_passwords`
and future ones), or drop `join_passwords` explicitly. **Scenario first:**
extend `bug_report` to save a join password with `mt_join_password_set` (or
write `join_passwords` into the config) and assert it is not in the ZIP; add a
`report::tests` case for a nested `join_passwords` map.

#### R2. Live changes are lost around a snapshot (High)

The host stamps a snapshot with `ws = order` when it builds it
([MtSync.gml:194](mod/mt/gml/MtSync.gml:194)). The file then goes through
compression, the transfer and the guest's wait for a free moment (up to 30 s
behind an open shop or dialogue, [MtSync.gml:460](mod/mt/gml/MtSync.gml:460)).
Live changes made after `ws` travel as ordinary messages and reach the guest
first (the companion compresses in `spawn_blocking` while later messages go
straight out). Then:

- **First join:** the guest is not `adopted` yet, so `wo`/`wd`/`wt` are
  dropped ([MtSync.gml:1005](mod/mt/gml/MtSync.gml:1005)), but `seen` is still
  raised to their `n`. The snapshot that follows does not contain them. The
  guest misses them until the next morning, and because `seen` already counts
  them, its own later changes to the same things are not detected as stale.
- **Every morning (and any re-request):** the guest is adopted, applies the
  changes to the old world, then the snapshot replaces the grids with the
  state at `ws`, wiping them.
- The guest's **own** changes made in that window are wiped locally the same
  way (the host has them, the guest no longer does), and the host does not echo
  a change back to its sender.

**Fix (suggested):** after a guest applies a snapshot it tells the host
(`wa { ws }`), and the host sends that guest every remembered change in
`_s.last` with `n > ws` (objects: `last.msg`; soil: `last.cell`, grouped into
`wt`). `_s.last` already holds exactly the newest change per object and soil
cell. Alternatively the guest buffers changes with `n > ws` while a snapshot is
pending and replays them, but that does not cover its own changes.
**Scenario first:** `live_during_snapshot`: the guest holds a shop menu open
(or a dev command delays the apply), the host places an object and the guest
breaks one, then the menu closes; compare `expect_same_world` on the farm. Run
it for the first join and for a morning.

#### R3. A farmhand with untouched gold is missing from the ledger (Medium)

In separate mode the host answers an unknown farmhand with `gm` without
`gold` ([MtMoney.gml:256](mod/mt/gml/MtMoney.gml:256)) and creates no ledger
entry; the entry is made by the farmhand's first `gr`. But
`mt_money_on_mode` sets `gold_reported = ARI.gold`
([MtMoney.gml:215](mod/mt/gml/MtMoney.gml:215)), and the tick only reports
when gold differs from that, so a farmhand that joins and does not earn or
spend anything never reports. The other report, `mt_money_report_now` from
`mt_farm_save_collect`, runs at the guest's own end-of-day save, which comes
after `new_day()`, i.e. about when the host applies a pending switch at its
own `new_day`: the two race. If the `gr` arrives after the switch to shared,
the host drops it (the `gr` handler only runs in separate mode). Then:

- **Switch to shared:** the farmhand is not in the ledger, so its gold is not
  added to the pool, and the broadcast `gm shared` overwrites its local gold.
  Gold is destroyed (DESIGN.md section 6).
- **Switch back to separate:** `mt_money_switch` only sends `gm` to online
  peers that have a ledger entry ([MtMoney.gml:196](mod/mt/gml/MtMoney.gml:196)).
  This farmhand gets none, stays in `shared` mode, and its gold filter cancels
  every change and sends `gd`, which the host now ignores: it cannot earn or
  spend anything until it rejoins.

Every wallet scenario calls `setup_golds` first, which changes gold and
therefore reports, so none of them hits this.

**Fix:** in `mt_money_on_mode`, when `gm` carries no `gold`, set
`gold_reported = -1` so the next tick reports. That alone fixes the main
case; the host-side part below is the safety net. On the host, also create the
ledger entry at the first `hi` of an unknown farmhand (gold unknown until its
`gr`), and in `mt_money_switch` send `gm` to every online peer with a `fhid`,
creating an entry with its share if it has none. **Scenario first:**
`wallet_untouched_farmhand`: a new farmhand joins and does nothing, the host
switches to shared, sleep; assert the pool includes the farmhand's starting
gold and `expect_ledger_matches`; switch back, sleep; assert the farmhand's
mode is `separate` and a purchase changes its gold.

#### R4. The hub's queue cap is the real transfer limit (Low)

`push` in `hub.rs` drops a peer whose queued bytes exceed `QUEUE_BYTES_LIMIT`
(32 MB, [hub.rs:27](companion/src/hub.rs:27)). The host's companion feeds a
world into its in-process hub over loopback much faster than a guest's
internet connection drains it, so a packed world over roughly 32 MB (less while
other traffic is queued) disconnects the guest with "cannot keep up" on every
attempt. The sender's own check (`MAX_COMPRESSED`, 64 MB) never fires first.
A fresh farm is 73 KB packed, so this is far off; it matters if late-game
worlds turn out large (N10). **Fix:** make the sender refuse above about half
the hub cap with the same clear message, or pace blob chunks on the hub side.

#### R5. Ghost draw errors are never counted to 60 (Low)

`step` resets `mt_errors` to 0 on success
([MtPlayers.gml:446](mod/mt/gml/MtPlayers.gml:446)); `draw` only increments
it. A ghost whose `draw` throws every frame while `step` works goes 0 → 1 → 0
and is never removed; the warning is only rate limited. **Fix:** separate
counters for step and draw, or reset only in the handler that failed.

#### R6. Host-only messages accepted from any player (Low)

The hub relays any message type from any player. These handlers do not check
`_peer.id == host_id`: `cg`, `cd` (claim granted / denied), `kg`, `kd` (chest
lock answers), `ix` (removes a dropped item everywhere)
([MtItems.gml](mod/mt/gml/MtItems.gml) `mt_items_on_message`). `gb` checks
the sender but not that `b` is a number. Only a buggy or modified game could
send them, but one stray message is enough to duplicate or delete an item.
**Fix:** check the sender as `ns`/`ng`/`gm`/`mi`/`wu` already do, and
`is_numeric(_d[$ "b"])`.

#### R7. The same farmhand in two games at once (Low)

Nothing refuses a second player with a `fhid` that is already online (the same
farmhand save copied to a second PC, or one player with two games). In
separate mode both get the same ledger balance and both report into it: the
last report wins and the other game's earnings or spending are lost.
**Fix:** in `mt_money_on_hello`, refuse (or at least warn about) a `fhid` that
another online peer already has.

#### R8. Unreadable inbound batch is skipped silently (Low)

`mt_ipc_pump` skips a batch it cannot parse and moves on
([MtIpc.gml:171](mod/mt/gml/MtIpc.gml:171)). Reliable messages in it are lost
and the session continues with a gap, the very case N6 now handles on the
write side with `mt_ipc_new_identity`. The companion writes atomically, so it
needs disk trouble or antivirus interference to happen. **Fix:** treat it like
the write side: warn and restart the session from a fresh snapshot.

#### R9. `peer_fhid` is kept after a player leaves (Low)

`mt_money_on_hello` returns early when `peer_fhid[<player number>]` already
holds the same `fhid` ([MtMoney.gml:242](mod/mt/gml/MtMoney.gml:242)), and
the map is only cleared on a session reset, not on `leave`. Hub ids count up to
253 and then wrap (`admit`, [hub.rs:522](companion/src/hub.rs:522)), so in a
long session the same farmhand can come back with its old number and get no
`gm` (no mode, no gold). **Fix:** remove the entry in the `leave` handler
(`mt_money_on_leave`, called next to `mt_night_on_leave`).

#### R10. Leftovers (Low)

- `mistria-together host`/`join` and the relay's start-up line point to
  "Multiplayer > Settings > Host through a relay"
  ([main.rs:119](companion/src/main.rs:119), [main.rs:158](companion/src/main.rs:158)).
  Since 1.5 the relay is set in Host tab → a farm → Host settings → Relay.
- Dev-only code lives in shipped files, outside the stub: `mt_sync_dev_command`
  and `dev_held`/`dev_corrupt` in `MtSync.gml`, `dev_fail_writes` in
  `MtIpc.gml`. It cannot be reached without the real `MtDev.gml`, so this is
  tidiness only; moving it into `MtDev.gml` would keep the release smaller.
- Passwords (the host's per farm in its sidecar, joins in the config) are
  stored in clear text. Fine for a game among friends; say so in the README
  next to the password setting.
- In this file: the "Automated checks" table below (23 tests, 15 GML files)
  and the "Game rig run" at the end (`animals_care` skipped, which T-a has since
  fixed) are out of date. Rerun the suite and replace both after the R fixes.

### Suggested order for the R findings

1. R1 (a small change in `report.rs`; ship it as 1.5.1, since a player could
   post a report any time).
2. R3 with its scenario (wallet conservation, like N1).
3. R2 with its scenario (wire change: bump `MT_PROTO`, update the message
   table in `AGENTS.md`).
4. R9, R6, R5, R8, R7, R4, R10.
5. Run the full rig suite and update the tables in this file.

Versions: R1 alone is `1.5.1` (no message change). R2 adds a message, so
everyone must update: release it with R3 and the rest as `1.6.0`, not as a
patch.

Re-checked against the code on 2026-12-03 (second pass, no fixes made): all
ten findings hold. R3's wording was corrected (the late `gr` is a race, not
always late); R2's suggested fix stays the host-side resend, because the host
does not echo a change back to its sender, so only the host can restore a
guest's own lost change.

---

## How this review was done

- Read the code that the previous fixes touched and the code around it:
  `MtBoot`, `MtNet`, `MtIpc`, `MtFarm`, `MtSync`, `MtNight`, `MtMoney`,
  `MtWorld`, `MtItems`, `MtMenu`, `MtMines`, and parts of `MtPlayers` and
  `MtProgress`. On the Rust side: `bridge.rs`, `blob.rs`, and the
  session/refusal parts of `client.rs` and `hub.rs`, plus the test harness,
  packaging script and workflows.
- **Not re-read line by line:** `install.rs`, `paths.rs`, `lan.rs`, `main.rs`,
  `MtUi.gml`, `MtDev.gml`. Items from the first review in those files are
  marked "not re-verified".
- Ran the project checks (results below) and the full game-rig suite (results below).

### Automated checks

| Check | Result |
| --- | --- |
| `cargo fmt --all -- --check` | pass |
| `cargo clippy --workspace --all-targets --all-features -D warnings` | pass |
| `cargo test --workspace --all-features --locked` (3 runs) | pass, 23 tests each run (12 unit, 1 lock, 5 refusals, 5 session), no flakes |
| `cargo build --release --locked` | pass |
| `python3 tools/lint-gml.py` | pass, 0 findings in 15 files |
| `tools/check-gml.sh` (source and staged package) | pass |
| `tools/check-versions.sh` | pass, all three are 1.3.0 |
| `tools/package-mod.sh` | exits 0, **but the ZIP is wrong** (N2) |
| Game rig, `gametest.py run --retries 0` | see "Game rig run" at the end |

---

## The things to fix first

| # | Problem | Section |
| --- | --- | --- |
| 1 | Shared wallet: every guest who leaves takes their old gold back while the pool keeps it (gold is created). Fix: host-held ledger, as in Stardew | N1 |
| 2 | The release ZIP ships the developer cheat hooks (`MtDev.gml`), not the stub | N2 |
| 3 | Two file transfers to the same guest cancel each other (concurrent sends + one-transfer-per-peer assembler) | N3 |
| 4 | Shared mines switched on (or restored) before a guest is online: no shared room list, layouts differ | N4 |
| 5 | A farmhand whose host leaves keeps playing in a world where nothing is saved, with no warning | N5 |
| 6 | `mt_ipc_write` ignores `file_rename`'s result: the M20 retry never fires, and Windows is unverified | N6 |
| 7 | A snapshot that fails to apply the same way every time loops forever, leaving a half-replaced world | N7 |

---

## New findings

### High

#### N1. Shared wallet creates gold when a guest leaves

**Done** as the host ledger (`MT_PROTO` 11). Verified: `wallet_conservation` (failed on the old model: the guest's old gold was still counted beside the pool), and all 12 wallet scenarios now also assert that the ledger total equals the gold players hold. `wallet_rejoin` and `wallet_first_day_tag` were changed to the new rule (leaving moves no gold; a new farmhand gets an `fhid` instead of `personal`). README describes the ledger (D-d).

When the host switches to shared, `mt_money_apply_mode` ([MtMoney.gml:150](mod/mt/gml/MtMoney.gml:150)) sets the host's gold to
`host gold + every guest's reported gold`. Each guest keeps its old gold in `_m.personal` ([MtMoney.gml:177](mod/mt/gml/MtMoney.gml:177)).

When a guest's session ends for any reason (Disconnect, connection lost, back to the title, the host quits), `mt_net_reset` → `mt_money_reset` runs `ARI.set_gold(_m.personal)` ([MtMoney.gml:207-218](mod/mt/gml/MtMoney.gml:207)). The guest gets its pre-shared gold back. The host's pool still contains that same gold. Example: host 1000, guest 500. Shared pool 1500. The guest leaves and has 500 again, the host still has 1500. Total 2000.

This breaks `DESIGN.md` section 6: "Gold is never created or destroyed by synchronization".

Related problems in the same code:
- `mt_money_reset` clears `_m.personal` but not the tag's `personal`, so a stale value keeps coming back from the sidecar ([MtFarm.gml:60](mod/mt/gml/MtFarm.gml:60), [MtFarm.gml:78](mod/mt/gml/MtFarm.gml:78)).
- A guest who is offline when the host switches back to separate gets no share of the pool.
- The money model keeps every guest's gold in two places, the host's pool and the guest's own save. H1, H2 and this finding all come from keeping those two in step.

**Fix (decided by the maintainer on 2026-12-02: do it the way Stardew Valley does).** The host's save is the only record of gold. The rules are in `DESIGN.md` section 6; how to build it is under "Host and guests: implementing the gold ledger" below. In short:
- the host's tag holds the wallet mode, the shared balance and one balance per farmhand, keyed by a permanent farmhand id;
- a guest's own gold is overwritten by the host's value whenever it joins, and its changes are reported to the host;
- switching uses every farmhand the farm knows, including offline ones;
- `personal` is removed entirely.

The rule is already written in `DESIGN.md` section 6 (this review); README still needs it (D-d).

**Scenario first:** `wallet_conservation`. Host 1000, guest 500. Switch to shared, then the guest leaves and rejoins. Switch to separate while the guest is away, then the guest rejoins. Reload both games. Assert after every step that the host's ledger total equals the gold everyone has, and that the offline guest got their share.

#### N2. The release ZIP contains the developer hooks

**Done.** `package-mod.sh` zips the staged folder and fails unless both the folder and the ZIP carry the stub; CI and the release workflow run it. Verified: the ZIP's `mt/gml/MtDev.gml` is the 420-byte stub.

`tools/package-mod.sh` copies the stub `tools/MtDev.release.gml` into the staged `$OUT/mt`, but it builds the ZIP from the unstaged source tree ([package-mod.sh:12](tools/package-mod.sh:12), `cd "$REPO/mod" && zipfile -c ... mt`). Verified: the ZIP's `mt/gml/MtDev.gml` is the full 29 KB file, byte-identical to `mod/mt/gml/MtDev.gml`. The staged folder (which the installer copies into MOMI) has the stub.

So the folder installed by `install` is fine. Anyone who uses the convenience ZIP gets the cheat and test hooks, which `MISTRIA_TOGETHER_DEV` turns on. This is the first review's L22, and that fix only covered the folder. CI's `gml-compile` checks the staged folder, so it cannot notice.

**Fix:** zip from `$OUT` (`cd "$OUT" && zipfile -c MistriaTogether-mod.zip mt`). Add a CI step that unzips the package and compares its `MtDev.gml` with `tools/MtDev.release.gml`.

### Medium

#### N3. File transfers to one peer can cancel each other

**Done.** Transfers go out one at a time per connection (a sender task with a queue), and the assembler keeps up to 3 open transfers per peer under one byte cap. Verified: `blob::tests::concurrent_sends_to_one_peer_both_arrive` (failed with "chunk for an unknown transfer" before), and 10 sync/night/farmhand scenarios in the rig.

Each `blob` request from the game becomes its own `tokio::spawn` running `blob::send` ([client.rs:638](companion/src/client.rs:638)). Each task compresses, then pushes its chunks into the shared `tx` queue. Two transfers that run at the same time interleave their chunks.

The receiver's `Assembler::push` keeps one open transfer per peer: chunk 0 of a new transfer drops any unfinished one ([blob.rs:156](companion/src/blob.rs:156)). The next chunk of the dropped one then fails with "chunk for an unknown transfer".

Every snapshot is two transfers sent back to back: `terrain`, then `world` ([MtSync.gml:185-188](mod/mt/gml/MtSync.gml:185)). A morning `send_all` and a per-peer `send_to` can also follow on the next frames.

- If the world's chunk 0 lands while the terrain is still in flight: the terrain is lost, the guest's pending snapshot waits for a terrain that never comes, and the guest only asks again after 10 seconds. The same race can repeat.
- Two world transfers in a row: the first is cut off.

It usually works today because the terrain is small and finishes first. That is timing, not design.

**Fix:** send transfers one after another per connection, using a single sender task with a queue. Or let the assembler keep a small number (2 to 3) of open transfers per peer, keyed by `(peer, id)`, with the total byte cap kept.

**Test:** a cargo test that runs two `blob::send` calls at once to one receiving `Assembler` and expects both files.

#### N4. Shared mines without a shared room list

**Done.** `mt_mines_host_make` tests the host's switch, and a joining guest triggers the list if it is still missing. Verified: `mines_restored_before_guest` (failed with no room list before; now same rooms and same floor digest).

`mt_mines_host_make` returns early unless `mt_mines_enabled()`, and that needs at least one peer online ([MtMines.gml:15-25](mod/mt/gml/MtMines.gml:15)). Both ways of turning the mines on usually happen while the host is still alone:

- `mt_world_on_online` restores the saved switch (`mines_pref`) the moment the host is welcomed, before any guest exists ([MtWorld.gml:46](mod/mt/gml/MtWorld.gml:46)). This is the M19 fix.
- The Options toggle (`mt_mines_host_set(true)`), if the host turns it on before anyone joins.

So `mine_itin` stays undefined until the next morning, and `mt_world_on_peer_joined` sends no `mi`. With the mines "on", every game seeds floor generation identically but picks its own rooms (`mt_mines_on_runner_created` returns when the itinerary is unknown). Players on "the same floor" then share one location key and exchange `wo`/`wd` for different layouts.

`mines_setting_kept` only checks the flag. `_mines.py` turns the mines on after `connect()`, so it never hits this.

**Fix:** in `mt_mines_host_make`, test `mt_world_state().mines` instead of `mt_mines_enabled()`. Also build the list in `mt_world_on_peer_joined` when the mines are on and `mine_itin` is undefined.

**Scenario:** host with the mines saved on hosts again; a guest joins; both enter floor 1; compare room ids and the world digest.

#### N5. A farmhand whose host goes away is left in an unsaved world

**Done.** `mt_farm_tick_offline`: 30 s after a joined farmhand loses its session (at once for "the host left"), a popup says nothing is saved, with Back to title / Keep waiting; it repeats every two minutes. Verified: `host_gone_notice` (host killed with the new `Game.kill()`; notice shown, save files unchanged). There was no notice at all before.

M6 now handles the fatal refusals (`mt_farm_tick_fatal`, [MtFarm.gml:429](mod/mt/gml/MtFarm.gml:429)) and an explicit Disconnect. When the host quits, crashes or loses its network, the guest gets `bye` → `mt_net_reset` ([MtNet.gml:152](mod/mt/gml/MtNet.gml:152)), which resets `adopted` (via `mt_world_reset` → `mt_sync_reset`). The companion retries every 3 seconds.

Meanwhile the farmhand keeps playing. Every save is vetoed silently by `mt_farm_save_guard` ([MtFarm.gml:456](mod/mt/gml/MtFarm.gml:456)). If they sleep, their own day ends offline and is not saved. Only a short toast and the HUD line say anything. `DESIGN.md` says a farmhand cannot be played without its host.

**Fix:** after about 30 seconds offline in the world as a farmhand, show a popup: "The host is gone. Nothing you do now is saved. [Back to title] [Keep waiting]". Repeat it, or block the bed while offline. Do the same at once for a `bye` whose reason says the host left.

**Scenario:** stop the host's game; assert that the guest shows the notice and that its save file hash does not change.

#### N6. Failed IPC writes are not noticed (and Windows is unverified)

**Done (defensive; Windows still unverified).** `mt_ipc_write` checks the files on disk instead of trusting `file_rename`, deletes an existing target and renames again, and warns. After 60 failed batch writes the game takes a new identity, so the companion drops the session and it rejoins with a full snapshot. Verified: `ipc_write_failures` (dev switch `ipc_fail`). A Windows player's logs (W2) should confirm the rename path.

`mt_ipc_write` calls `file_rename(_tmp, dest)` and returns `true` without checking the result ([MtIpc.gml:44](mod/mt/gml/MtIpc.gml:44)). Only an exception counts as a failure, so the retry added for M20 (`flush_fail`, [MtIpc.gml:165-190](mod/mt/gml/MtIpc.gml:165)) never fires for a rename that simply fails.

`game.json` and `control.json` are overwritten in place every time. If GameMaker's `file_rename` refuses to replace an existing file on Windows (the companion side assumes it can fail, see `write_atomic` in [bridge.rs:210](companion/src/bridge.rs:210)), the heartbeat or a menu choice could stall silently. **(verify on Windows)**

The give-up branch also drops reliable messages after 60 failures without resetting the session. The first review asked for a reset, and the fix-pass log claims one.

**Fix:** use `file_rename`'s return value. For files that are replaced, delete the target first when the rename fails. On give-up, reset the session (`mt_net_reset`) so the snapshot path restores state. There is no Windows machine for testing, so make this robust without relying on a test: check the result, fall back to delete-then-rename, and log a clear warning. Ask a Windows player to send logs after a session (W2 makes that easy).

#### N7. A snapshot that cannot be applied loops forever on a half-replaced world

**Done.** Failed locations are logged by name with the attempt number; after 3 failures the guest stops asking and shows "Could not load the host's farm (<place>)… different version of Fields of Mistria or other mods" with Back to title. Verified: `world_unloadable` (dev `corrupt_snapshot`; the host sent the world 3 times, then no more).

When some locations fail to load, `mt_sync_apply_snapshot` ([MtSync.gml:274](mod/mt/gml/MtSync.gml:274)) has already replaced `DYNAMIC_GRIDS` and every location that did load, and has moved the player through the taxi. It then leaves `adopted = false` and asks again ([MtSync.gml:375](mod/mt/gml/MtSync.gml:375)).

A failure caused by the data, for example a host on a different game build or a modded object, fails every time. The guest re-downloads a multi-megabyte world every 10 seconds, cannot save, and only sees "Could not load the host's world; still trying" once. The guest also stays in the session, so it still counts for the night's ready set.

**Fix:**
- Log which location failed and why, once per snapshot.
- After 3 failures, stop asking automatically and run the N5 popup ("Could not load the host's farm (location X). [Back to title]").
- Mention a game-version difference in the text.

#### N8. Adopting an unmarked save fails when it has a sidecar of another role

**Done.** While adopting for the farm being joined, a non-farmhand sidecar gives way to the farmhand tag (a farmhand sidecar, with its id, is kept). Verified: `farmhand_adopt_copy`, extended with a host-tagged copy.

`mt_farm_adopt_save` ([MtFarm.gml:314](mod/mt/gml/MtFarm.gml:314)) sets `_f.pending` to a farmhand tag and loads the save. `mt_farm_save_apply` ([MtFarm.gml:78](mod/mt/gml/MtFarm.gml:78)) then prefers the file's own sidecar (`if (is_struct(_data)) _f.tag = _data`) and throws `pending` away.

A save with the host's farm id and a `role: "host"` sidecar loads as not-a-farmhand. That is exactly the case where this player once hosted a copy of the farm, for example when hosting moved between friends. The world-entry check does not catch it (it only looks at farmhands). The welcome gate then refuses with a toast after the backup was made and the world loaded.

**Fix:** in `mt_farm_save_apply`, when `_f.pending` is a farmhand tag for the same farm id as `_f.joining`, keep `pending` (and write it to the sidecar on the next save). Extend `farmhand_adopt_copy` with a save that carries a host tag.

### Low

- **N9. Receiving a transfer still decompresses on the async loop.** **Done:** the assembler only collects chunks; `blob::unpack` runs in `spawn_blocking` from a task that hands files to the game in arrival order (code, cargo test and rig). `Assembler::push` (up to 64 MB of inflate plus a file write) runs inside the client's `select!` loop ([client.rs:536](companion/src/client.rs:536)). Pings and relays stall meanwhile. This is the leftover of M13. Move it to `spawn_blocking`.
- **N10. Transfer size limits are not symmetric.** **Done:** the sender refuses files over the receiver's 64 MB raw limit with a clear log line; the companion logs "sending world (N KB, M KB packed)" and the mod logs the snapshot size. A fresh farm's world is 754 KB raw, 73 KB packed; late-game sizes still to be seen. The receiver refuses `raw_len > 64 MB` ([blob.rs:191](companion/src/blob.rs:191)). The sender only checks the compressed size. A late-game world over 64 MB raw would be refused on every attempt, and the guest would loop silently (N7). Log the snapshot's byte size in "sent world snapshot ..." and refuse to send with a clear message above the limit. **(verify real snapshot sizes in the rig)**
- **N11. Ghosts are not removed after repeated errors.** **Done:** a ghost is destroyed after 60 failures in a row (its look is dropped, the tick makes a new one), and `a`/`m` are range-checked against `AnimationName.LEN` (code only; the movement and items scenarios still pass). `step`/`draw` are wrapped now (H8), but a ghost that throws every frame keeps doing so; the warnings are only rate limited. Count failures and destroy the ghost after about 60 in a row. Also range-check `a`/`m` against the animation count.
- **N12. `mt_sync_enabled()` always returns true** **Done:** removed with its call sites (code only). ([MtSync.gml:69](mod/mt/gml/MtSync.gml:69)). It is left over from removing `sync_world` (H7). Remove it and its call sites.
- **N13. The untagged-twin cleanup is a guess.** **Done, narrowed:** twins are only looked for in the 5 s after a room entry or a scene end, when the game re-creates its copies, so a later untagged drop is never taken for one. Which game drops fire `items.dropped` is still not checked in the rig. Verified: the items scenarios pass. `mt_items_drop_untagged_twins` destroys any untagged item of the same `item_id` within 4 px of a tagged one ([MtItems.gml:326](mod/mt/gml/MtItems.gml:326)). An untagged item the game spawns itself, such as a drop from a broken object if that does not fire `items.dropped`, next to a tagged stack would disappear. **(verify in rig which drops are tagged)**
- **N14. "Session is full" is treated as permanent.** **Done:** both notices say "Try again later, when someone has left" (code only). The companion waits 24 hours and the farmhand is sent to the title, though a slot can free up a minute later ([client.rs:334](companion/src/client.rs:334)). Acceptable, but say "try again later" in the notice.
- **N15. Leftover first-review items checked here:**
  - M2: the "waiting for the host's morning" popup can still be dismissed for good after three reopens. That is on purpose; keep it in mind with N5.
  - M10: **verified** in the game script: `sell_shipping_bin_items` always ends with `ARI.modify_gold(gold_earned)`, also for an empty bin.
  - M12: a refused shared-wallet spend still keeps the item (documented).
  - M16: `mt_ipc_read_link` marks the companion gone 150 frames after its heartbeat stops changing (code read); nothing more planned.
  - U12: the bed-wait text is static and the HUD shows who is ready (UI rework).

---

## Found while running the suite again (2026-12-02)

- **N16. Nearby on one machine was a coin flip behind a firewall.** **Done:** Linux sends the local beacon to the loopback broadcast. Verified: `lan::local_beacon_tests` (failed before), `join_tab_lan`. Between two computers the firewall must still allow UDP 7778 (README).
- **N17. A slow companion made the game read the previous query's answer.** **Done:** `link.json` carries `info_nonce`. Verified: `join_locked_prompt` with the guest's companion paused (failed before).

---

## Other work (approved by the maintainer, 2026-12-02)

- **W1. Version plan and release checklist.** **Done:** `AGENTS.md` "Version plan" and "Release checklist"; versions bumped to 1.3.1 for the N2 patch. Write it in `AGENTS.md`, replacing the single "latest release" line:
  - 1.3.1: N2 only (the ZIP), as a quick patch;
  - 1.4.0: the N findings, including the gold ledger (wire change, everyone must update);
  - 1.5.0: the UI rework.

  Add a short release checklist: the full rig suite, `package-mod.sh` with the ZIP check from N2, `check-versions.sh`, and the README updated for anything players see.
- **W2. "Copy logs for a bug report".** **Done:** `mistria-together logs` and Multiplayer > Copy logs for a bug report (the game asks its companion, which answers in `report.json`). ZIP writer without new dependencies; passwords are stripped from every JSON copied, saves are never included. Verified: `bug_report` and cargo tests `report::tests`. The game version is not in the report (the companion cannot see it). One action (in the F9 panel, and `mistria-together logs` in a terminal) that writes a ZIP to the desktop or the downloads folder. It contains the mod log, the companion log (`companion.log` and `companion.log.old` in the install folder), the versions (mod, companion, game, `MT_PROTO`), the OS and the current `link.json`/`game.json`. Never include saves or the password: strip `password` from any config file copied. Tell the player where the file is.
- **W3. Prune save backups.** **Done:** adopted copies get a `backups/index.json` entry and only the newest 3 per save file are kept; the first-join backup is never touched (`AGENTS.md` updated). Verified: `farmhand_adopt_copy` checks the index (the deletion of a 4th copy is code only). `mod_data/mistria_together/backups` gets an `adopted_*` copy for every adopted save and a first-join copy per farmhand file, and nothing is ever deleted. Keep the newest 3 per farm id and delete older ones when a new backup is written. Never delete the only backup of a file. `AGENTS.md` says never to overwrite the guest-save backup on reconnect; pruning old *extra* copies does not break that rule, but write that down in `AGENTS.md`.
- **W4. Hide settings players do not need.** **Done** for the README table; `show_hud` waits for the UI rework. Remove `smoothing_frames`, `send_interval` and `no_focus_pause` from the README settings table; they stay in the config file with their defaults. `show_hud` goes with the UI rework (step 7).
- **W5. `.gitignore`:** `__pycache__/`. **Done** in this review.
- **W6. Remove the terminal `host` and `join` commands.** **Done:** `control.json` has `relay`, the game has Settings > Host through a relay, and `host`/`join` print a pointer to the menu and exit 2. Verified: `session.rs` `host_through_a_relay_from_control_json` (failed before: hosted locally), `tests/cli.rs`. The background companion plus the in-game menu does both, and running a terminal session next to the background companion is what broke sessions before (H6). Keep `relay`, `install`, `uninstall` and `daemon`.
  - **Catch:** hosting *through a relay* is only possible with `mistria-together host --relay <server>` today. `control.json` has no relay field (`desired_from` always builds `Desired::Host { relay: None }`, [client.rs:96](companion/src/client.rs:96)). Before deleting the command, add an optional `relay` address to the `host` control and to Host settings in the menu ("Host through a relay server", empty = direct). Later this becomes the Servers section of the Join tab.
  - Remove the `Host`/`Join` variants from the CLI (`main.rs`) and the terminal-only address printing; keep the internal `Mode`/`Desired` types the daemon uses.
  - Update the README "Command line" section, and the troubleshooting text that mentions terminal mode.
  - **Tests:** a `session.rs` test that hosts through a relay using only `control.json`, and a test that `mistria-together host` now exits with a short message pointing at the in-game menu.

## Tests, CI and tools

- **T-0. Change the harness before the fixes that need it.** **Done:** `ledger`/`total_gold` (N1), `Game.kill()` (N5), `corrupt_snapshot` (N7), concurrent `blob::send` test (N3), plus `ipc_fail`, `mine_info`, `offline_notice`. The findings above need commands the harness does not have yet. Add them first, in one commit, before the fixes:
  - `ledger` and `total_gold` for N1;
  - a way to kill a game abruptly (`Game.kill()`, no clean quit) for N5;
  - a dev command that corrupts one location in the next outgoing snapshot for N7;
  - a cargo test helper that runs two `blob::send` at once for N3.

  The UI rework has its own harness step (see "UI rework", Step 0).
- **T-j. The rig suite is slow: about 34 minutes for 67 scenarios, about 30 seconds each, one after another.** Measured on 2026-12-02 with a timing wrapper around the harness (three scenarios: `join_snapshot`, `night_both_sleep` 43 s, `wallet_switch_to_shared` 35 s), plus the full-run log. Where the time goes, for the whole suite:

  | What | Per scenario | Suite (approx.) |
  | --- | --- | --- |
  | Booting 2 to 3 fresh game instances (`wait[in_world]`) | ~10 s | ~11 min |
  | Connecting: farmhand join ~3 s, closing character creation ~2 s, teleport wait, then fixed `sleep(3)` in `connect()` and `sleep(2)` in `run_scenario` | ~8–10 s | ~9 min |
  | Fixed `time.sleep` in scenarios and helpers (about 110 calls, many 2–3 s; `go_home` alone sleeps 2 s per use) | varies | ~5 min |
  | Nights (16 scenarios): the game's own summary (its button appears about 4 s after it opens), plus `finish_night` polling once a second | ~15–20 s | ~5 min |
  | MOMI install at the start | n/a | 3.5 s (not a problem) |

  The machine has 20 cores and about 50 GB of free memory; the suite uses one scenario at a time.

  **Fix, in order of payoff:**
  1. **Run scenarios in parallel** (`gametest.py run --jobs N`). Each worker gets its own instance names (`w2p1`, ...), its own port (`17777 + 10 * worker`) and its own LAN beacon port. The beacon port is a constant today (`BEACON_PORT = 7778`, [lan.rs:18](companion/src/lan.rs:18)); make it overridable with an environment variable like the game port, or `menu_lan_join` sees other workers' hosts. `rig.sh stop` kills every rig game: only call it at the very end. Expected: about 10 minutes with 4 jobs.
  2. **Show where time goes.** Print each scenario's duration and the slowest ten at the end of a run.
  3. **Quick tier.** Give scenarios `TAGS` (`menu`, `night`, `wallet`, `items`, `mines`, `farmhand`, ...) and add `run --tag X` and `run --quick` (one or two per area, under 5 minutes). Use these while working on a fix; run the full suite before a release.
  4. **Trim the connect step.** In dev mode, do not open character creation for a new farmhand unless the scenario asks for it (saves the 2 s close). Replace the fixed `sleep(3)` and `sleep(2)` in `connect()` / `run_scenario` with waits on real state.
  5. **Keep games running between scenarios** (optional, measure after 1): a dev `reset` command (back to the title, delete the instance's saves and `mod_data`, reset `global.__mt`) instead of a cold boot, saving about 10 s per scenario. Only if it proves to leak no state: run the suite both ways and compare.
  6. **Shorter fixed sleeps.** Waits for something to arrive become `until(...)`; "nothing may happen" windows can usually be 1 s instead of 2–3 s. `finish_night` can poll every 0.3 s.
  7. **A prepared farm save as a fixture** for the host instead of a new game every time. It loads faster than character creation, and it can contain an animal, which also fixes T-a.

  Do 1 to 4 first, before the T-0 harness commands. Every later fix runs the suite several times.

  **Steps 1 to 4 done.** `--jobs N` (worker instances, ports and `MISTRIA_TOGETHER_BEACON_PORT`), timings and the slowest ten, `TAGS`/`QUICK` with `--tag`/`--quick`, character creation skipped unless `CUSTOMIZE = True`, and the fixed `sleep(3)`/`sleep(2)` replaced by waiting for the teleport to finish (`traveling` in the dev state). Verified: `run --quick --jobs 4` passed 14 of 14 in 106 s. Steps 5 to 7 are optional and not done.
- **T-a. `animals_care` passes without testing anything.** **Done:** the harness has a real SKIP result (`raise Skip(...)`), counted and listed separately. Now it runs for real: the dev command `animal_add` builds a small coop with a chicken on the host's farm before the guest joins (verified: `animals_care` passes; the guest's petting reaches the host). It prints "SKIPPED" and returns, so the runner counts it as a pass ([animals_care.py:15](tools/gametest/scenarios/animals_care.py:15)). Either give the harness a real SKIP result (counted separately and shown in the summary), or set up an animal with a dev command so the scenario runs.
- **T-b. No conservation checks for money.** **Done:** `ledger`, `total_gold`, `held_gold` and `expect_ledger_matches` in `_wallet.py`, asserted in every wallet and money scenario. Every wallet scenario checks one balance. Add a helper `total_gold(session)` and assert it in every wallet and money scenario (N1).
- **T-c. Mines scenarios turn the mines on after connecting.** The restore path is not covered (N4). **Done:** `mines_restored_before_guest`.
- **T-d. No test for concurrent transfers** (N3), and none for an unappliable snapshot (N7). Concurrent transfers: **done** (cargo test). Unappliable snapshot: **done** (`world_unloadable`).
- **T-e. Pure-logic unit tests still need the game.** `unit_pure_logic` runs `selftest` in the rig, so CI never checks `mt_night_all_ready` or `mt_money_split`. This is still open from the first review's T1. `AGENTS.md` now says CI does not cover them (done in this review); a small GML probe runner is optional.
- **T-f. The package is checked unpacked, not as the ZIP.** See N2. **Done** with N2 (`package-mod.sh` checks the ZIP).
- **T-g. The release workflow skips `check-gml.sh`.** It runs the lint, fmt and clippy, but never compiles the GML of the package it publishes. `macos-latest` still builds Apple Silicon only, with no Intel build or universal binary. **Done:** the release has a `gml-compile` job the publish step needs, and macOS builds a universal binary with `lipo` (code only; checked on the next tag).
- **T-h. The rig is Linux-only, and nothing checks Windows file behaviour** (N6). The maintainer has no Windows machine. CI runs the Rust tests on Windows, which covers the companion's side only. Keep Windows-sensitive GML code defensive (N6) and rely on player logs (W2).
- **T-i.** About 113 `time.sleep` calls remain in the scenarios. The first review accepted them; T-j step 6 now asks to shorten them for speed, nothing more.

## Documents

- **D-a.** `AGENTS.md` said the latest release is `1.2.2`; fixed to `1.3.0` in this review.
- **D-b.** `IMPLEMENT.md` was a finished phase checklist that still ticked work that does not exist (0.4 pure-logic unit tests). Done in this review: its still-useful parts (GML rules, how to read the game's scripts, the test harness, verified game facts, the message reference) moved to `AGENTS.md`; the checklist was removed. Keep the message table in `AGENTS.md` in step with the code, including the new wallet messages.
- **D-c.** **Done.** README: "your solo saves are never touched" is true for the join paths now. The adopt flow (M8) does change a save the player confirms, after a backup. Say so in one line.
- **D-d.** **Done.** README: describe the wallet as in `DESIGN.md` section 6 (one record of gold, held by the host; switching includes offline farmhands). `DESIGN.md` is already updated.

---

## Host and guests: implementing the gold ledger (N1)

The rules for the host/guest architecture are now in `DESIGN.md`: section 2 (host authority, farmhand identity, no play without the host), section 6 (money) and section 13 (snapshots and live changes). The decisions table there records why. This section only covers how to build the gold part.

- **Farmhand id:** generate `fhid` at creation in `mt_farm_enter_create` and store it in the farmhand tag. Existing farmhands without one get it on their next save. Send it in `hi`. The host keeps a roster in its tag: `fhid` → name, last seen.
- **Ledger in the host tag:** `wallet`, `shared`, `farmhands: { <fhid>: { gold, name } }`. `mt_farm_save_collect` writes it, `mt_farm_save_apply` reads it.
- **Join:** the host sends `gm { mode, gold }` with this farmhand's balance (separate) or the shared balance (shared); the guest sets `ARI.gold`. An unknown farmhand starts at its current gold. That also migrates 1.3 farmhands; drop their old `personal` field.
- **Separate mode:** `gr` carries `fhid`; the host updates the ledger entry. The guest also sends a final `gr` right before it leaves or saves its own day, so the last half second of changes is not lost; the host's ledger is written with the host's own saves.
- **Switches:** use the whole roster, online or not, as in `DESIGN.md` section 6.
- **Remove** `_m.personal`, the tag's `personal`, and the restore in `mt_money_reset`.
- **Messages:** `gm` gains `gold`, `gr` and `hi` gain `fhid`. Bump `MT_PROTO` and update the message table in `AGENTS.md`.
- **Shipping bin, separate mode:** unchanged (even split among players online). Stardew pays each player for what they shipped; only change this if the maintainer asks.
- **M22, live changes through the host: done** (`DESIGN.md` section 2; `MT_PROTO` 12). Guests send `wo`/`wd`/`wt` to the host, which orders them and answers a stale one with its own version. Verified: `live_conflict` (before, a guest's stale hit brought back an object the host had removed). Not covered: a guest-to-guest conflict has no scenario of its own (same code path), and items or experience already gained by the losing player stay.

## UI rework (decided by the maintainer, 2026-12-02)

**Done** (`MtScreen.gml`, pictures in `docs/ui/`). Step 0: shortcuts `session_host`/`session_join`/`session_off`/`friend_add` call the screens' own functions; `ui_open`/`ui_page`/`ui_tap`/`ui_type`/`settings_category` press real buttons; `toggle_hud`, `smoothing` and the global `password` are gone. Step 1: spike answers in `AGENTS.md` ("Found while building the 1.5 menus"). Steps 2 to 8: one Multiplayer screen with Join and Host tabs (Nearby refreshes every half second, Friends, Add friend that joins once or saves), locked farms ask for their password when chosen (the query now carries it, so a wrong one is refused before any world: `refusals.rs`), "Continue as <name>" / "Create farmhand", Host tab with Host settings (password per farm, wallet, shared mines, relay; stored in the farm's tag, a wallet change applies through the ledger when the farm loads), the F9 panel, no HUD apart from the ready list and the pause line, popups for a host that cannot host, Settings > Multiplayer (player names, key), README and READ-ME-FIRST. Verified: `menu_pages_open`, `host_from_title`, `join_tab_lan`, `join_locked_prompt`, `ui_screenshots` (manual) and the full suite.
Deviation: `MT_CONFIG_VERSION` stays 2. Raising it makes MMAPI discard the whole config (the player's friends); the removed keys drop out because the config struct is rebuilt on load. Settings > Multiplayer now changes the multiplayer key too (F5 to F11; verified by `menu_pages_open`, which checks the key is bound, not a real key press). Open: the U12 bed-wait text is unchanged.

The look of the menus is fine; the structure is not. The target is written down in `DESIGN.md` section 10 (Terraria-style Join / Host tabs, host settings before Play, no permanent HUD, preferences in the game's own Settings). This section is the work list. Do it after N1 to N8: it touches the same menu and HUD code, and the bug fixes are smaller.

### What is there today, and what goes

| Today | Where | Target |
| --- | --- | --- |
| Title → Multiplayer → list **Join / Host / Settings** | `mt_menu_main` ([MtMenu.gml](mod/mt/gml/MtMenu.gml)) | one Multiplayer screen with **Join** and **Host** tabs |
| Join → second list **Nearby Games / Saved Friends / Add Friend / Direct Join** | `mt_menu_join_menu` | Join tab shows Nearby and Friends at once; **Add friend** at the bottom; typing an address is part of Add friend |
| Host → "hosting starts as soon as you load a save", then the player loads a save from the game's menu | `mt_menu_on_host` | Host tab lists the player's farms → **Host settings** → **Play** loads and hosts |
| Password: a global setting in Multiplayer → Settings | `mt_menu_change_password` | host: in Host settings, stored per farm; guest: asked when joining a locked farm |
| Wallet and mines: only in the F9 Options during a session | `mt_menu_options` | also in Host settings before Play; F9 keeps them for changes mid-session |
| **HUD On/Off**: the status line and player list in the top-left corner ("Hosting", "Playing together", ping) | `MtUi.gml`, `show_hud` | removed; toasts at start and on join/leave, popups for errors; the corner only shows the night ready list and a pause line |
| **Names On/Off**: name tags above other players | `name_tags` | kept, moved to the game's Settings → Multiplayer |
| **Smoothing N**: how many frames behind real time other players are drawn (higher = smoother on a bad connection, but more delayed) | `smoothing_frames` | removed from the menu; config file only |
| Multiplayer key (F9) | `menu_key` | shown in the game's Settings → Multiplayer |

### Step 0: the test harness first

Today the scenarios never touch the menus the player sees. The dev command `menu` calls the menu's functions directly (`mt_menu_set`, `mt_menu_on_host`, ...): `host` is used in 17 places, `join` in 7, `off` in 8, plus `password`, `smoothing`, `toggle_hud`, `toggle_names`, `friendadd` and `friendjoin`. `title_join` skips the Join screen as well. That is why a menu that throws (the `is_callable` crash) was only found by a manual screenshot pass. After the rework several of these actions point at functions that no longer exist.

Before building any screen:

1. **Split the dev commands in two** (`MtDev.gml`, and `tools/MtDev.release.gml` stays a stub):
   - *Shortcuts* that set state directly, kept for speed in the 60+ scenarios that are not about menus. Rename them so the intent is clear (`session_host`, `session_join`, `session_off`), and route them through the same functions the new screens call. A shortcut must not have its own code path.
   - *UI driving*, which presses real buttons: `ui_page` returns the open page's id and the labels of its visible buttons and rows; `ui_tap {label}` taps the button or row with that label through `ANCHOR.tap_node` (the night scenarios already tap the summary button this way); `ui_type {text}` answers the open text input. A scenario then reads like a player: `ui_tap Multiplayer`, `ui_tap Host`, `ui_tap <farm>`, `ui_tap Play`.
2. **Remove the actions for settings that go away** (`toggle_hud`, `smoothing`, global `password`). Change the scenarios that use them to the new places (Host settings, the game's Settings).
3. **Write the UI scenarios listed under "Tests" below first**, with the UI-driving commands. They fail until the screens exist, which is the "scenario before feature" rule from `AGENTS.md`.
4. **Keep `Session.connect()` on the shortcuts,** but make one scenario per flow (host from the Host tab, join from Nearby, join a friend, join a locked farm) go through the real screens end to end.

### Steps

1. **Check what the game's UI allows (rig spike, before writing menus):**
   - Can `ui.menu_opened` for `Menu.Settings` add a category to `SettingsMenu`? (`create_category`, `checkbox`, `button` exist in `scripts/UI/Anchor/Menus/SettingsMenu.gml`; categories are made in the constructor.) If not, add a "Multiplayer" button inside the Gameplay category that opens this mod's popup.
   - Can a panel with two tab buttons and a scrolling list be built from `ANCHOR.nine_slice` the way the title button is (`mt_menu_title_add_button`)? Reuse the row look of the game's `LoadMenu` (`scripts/UI/Anchor/Menus/LoadMenu.gml`, which lists `Setup.save_manager` saves with per-row options) for the Host tab.
   - Record the answers in `AGENTS.md` under "Verified game facts".
2. **Multiplayer screen with tabs.** Replace `mt_menu_main`, `mt_menu_join_menu`, `mt_menu_nearby` and `mt_menu_friends` with one screen. Nearby refreshes from `link.json` every half second while open; no Refresh button. Friends rows can show "online" when a quick `query` answers (optional).
3. **Join flow.** Selecting a row → password prompt if `locked` and none is known for that address (remember it per friend entry, not globally) → existing farmhand step (`mt_farm_on_info`): "Continue as <name>" / "Create farmhand". The "Contacting..." popup with Cancel stays.
4. **Host tab and Host settings.** List `Setup.save_manager.get_saves_ordered()` minus farmhand saves (tag role `farmhand`). Host settings reads and writes the farm's host tag (`wallet`, `mines`, new `password`). **Play** writes `control.json` `host` with that password and calls `Setup.enter_game(LoadState.Load(...))`. Hosting from F9 inside a solo game stays possible (same settings popup), so nobody has to go back to the title.
5. **HUD.** Remove the status line and player list. Keep the night ready list and the pause line. Toasts: "Hosting <farm>" (with the address line for internet play), "<name> joined / left". Popups for: cannot host (port in use: show `link.detail`), refused (wrong password, full, other version), host gone (N5), world could not load (N7).
6. **F9 panel.** Players online with ping, host addresses, host controls, Leave / Stop hosting with confirmation. Remove its Settings button.
7. **Settings.** Game Settings → Multiplayer: Show player names, Multiplayer key. Remove `show_hud` and the in-menu smoothing and password entries; bump `MT_CONFIG_VERSION` and drop the removed keys on load.
8. **Docs.** README "Play" steps, the settings table (`show_hud` gone, `password` per farm) and every "F9 menu" mention; `packaging/READ-ME-FIRST.txt`.

### Tests

- Extend `menu_pages_open` to open every new page (both tabs, Host settings, F9 panel, the Settings section) and fail on any thrown error. That is how the `is_callable` crash was found last time.
- `host_from_title`: Host tab → pick the farm → set wallet shared and a password → Play → online as host with that wallet; the tag keeps both after a reload.
- `join_tab_lan`: the guest's Join tab lists the host under Nearby within 5 seconds; picking it reaches the farmhand step.
- `join_locked_prompt`: a locked host; joining asks for the password; a wrong one shows the refusal popup and does not enter a world.
- Rig screenshots of each page (the harness has `screenshot`) attached to the commit message, so the maintainer can check the look.

## Suggested order of work

Steps 0 to 8 are done (marked in place above). Left over, all optional or waiting on others: T-j steps 5 to 7 (keep games between scenarios, shorter sleeps, a farm fixture, which would also let `animals_care` run), T-e (a GML probe runner), a Windows player's logs for N6, real late-game snapshot sizes (N10). Releasing (tags for 1.3.1 to 1.5.0) is the maintainer's step.


0. T-j steps 1–4 (parallel runs, timings, quick tier, faster connect), then T-0 (the harness commands the fixes below need; scenario first means the harness comes first).
1. N2. One line in `package-mod.sh` plus a CI check. Ship a 1.3.1 with it. It needs no harness work, so it may go before step 0.
2. N1 as the host ledger (rules in `DESIGN.md` section 6, already written; implementation notes below): the `wallet_conservation` scenario first, then the code.
3. N3 and N9: send transfers one at a time, decompress off the loop, cargo test for concurrent sends.
4. N4: build the mines room list when the switch is restored; scenario.
5. N5 and N7 together: one "host gone / world cannot load" popup with Back to title; scenarios.
6. N6: rename result, delete-then-rename fallback, session reset on give-up (no Windows machine: keep it defensive).
7. N8, then the low items, the test and document items, and W1 to W4 and W6 (W1's 1.3.1 patch can go out right after N2; W6 changes what players type, so it belongs in 1.4.0 or 1.5.0, not a patch).
8. The UI rework: harness step 0 and its failing UI scenarios first, then the UI spike, then the screens.

---

## Game rig run

Full suite after the fix pass and the UI rework (1.5.0 on `main`),
`tools/gametest.py run --jobs 4 --retries 0`: **75 of 76 scenarios passed,
1 skipped (`animals_care`: a new farm has no animal, T-a), 313 assertions, 0
failed, in 612 s** (it took about 34 minutes one at a time). The cargo tests,
`lint-gml.py`, `check-gml.sh` (source and package) and `check-versions.sh`
pass.
