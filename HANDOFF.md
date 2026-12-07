# Mistria Together: hand-off for the next session (after the 1.6.0 review)

Reviewed on 2026-12-02 at commit `ed4d417` (release 1.3.0, `main`).

The first review (1.2.2, commit `15173ba`) and the fix pass that followed are
summarised in "Status of the 1.2.2 review" below. That review's long status log has been
replaced by this document. Everything here is either **new** or **still open**.

## How to work from this file

- Follow "Suggested order of work" at the end. One finding is one commit (or a few), and the commit message names the finding (`N4: ...`).
- Scenario first: write the test named in the finding, see it fail for the expected reason, then fix, then run the affected tag or quick tier. Run the full suite before a release.
- Rules belong in `DESIGN.md`, facts about the game in `AGENTS.md`, work here.
- When a finding is done, mark it **done** in place and write one line saying what verified it (scenario name, test, or "code only"). Do not append a running status log; the last review's log had to be thrown away.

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
