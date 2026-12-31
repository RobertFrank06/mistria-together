# Contributor and Agent Notes

**Starting a new session?** Read [TODO.md](TODO.md) first: the list of
what is wrong and what is missing. Then [DESIGN.md](DESIGN.md) for the rules the fixes must follow, and
[docs/MECHANICS.md](docs/MECHANICS.md) for the state of each game system. If
`TODO.md` is missing or empty, there is no planned work: ask the maintainer.
Finished review notes are in git history: `git show 2628117:HANDOFF.md` (N, R,
V, X, Y findings) and `git show 7ef2ab9:review-notes/saves.md` with the files beside
it (2026-12-27; lost or doubled items are S1 there).

## Ownership and attribution

- Robert (`RobertFrank06`) is the project owner and maintainer.
- Claude and Codex are assistant tools used by the maintainer; do not list or
  credit them as project authors or contributors.
- Versions: move through the `1.x` line for ordinary updates. Reserve a new
  major version such as `2.0.0` for a genuinely major compatibility or product
  change. Use patch versions for fixes between minor releases.

## Version plan

| Version | Content |
| --- | --- |
| up to `1.6.0` | tagged; what each held is in git history (`git log --oneline v1.6.0`) |
| `1.6.1` | the V findings of the 1.6.0 review and the X fix pass (wire change: `MT_PROTO` 14, new game messages `wg`, `mq`, `mr`, `bq`, `dc` and fields `hk`, `us`, `hp`, snapshot `daycare`; everyone must update); tagged `v1.6.1` |
| `1.6.2` | Y findings after 1.6.1 and the shared town rank (wire change: `MT_PROTO` 30 (also `hi` field `pl` and `gr` field `pd` for an unpaid shipping share, also item field `dpp`, `wo` field `dp`, `ms` field `o`, `hi` fields `gv` `mods`, `ps` fields `mn` `mt` and pose fields `mf` `mox` `moy` for a mount, `bx` `by` `bs` `bi` for a bobber, `fg` for Fire Breath, `pl` `pli` for a pet's coat), new game messages `mk`, `ch`, `ms`, `pk`, `tq`, `tg`, `bn`, `rg`, `rt`, `dc` decided by the host, `wu` field `sc`, `ft`, `an` fields `bt` `bw` `o`; everyone must update); tagged `v1.6.2` |
| `1.6.3` | Steam stays open while the game is at the title (in `1.6.2` it closed after 15 s: no friends list, no joining) and is let go after the game closes (`supervise` in `main.rs`), a won mine fight stays won for the day, other players drawn 2 frames sooner (setting `draw_delay` replaces `smoothing_frames`), animals moved right after a world loads (no wire change: plays with `1.6.2`); tagged `v1.6.3` |
| `1.7.0` | money, mines and town rank shared by default, animals traded and the house decorated by anyone, a new farm made in the Host tab is hosted by itself, simpler menus, the story and town quests played together, villagers and monsters in the same place (wire change: `MT_PROTO` 31, new game messages `aa` `ar` `ax` `de` `st` `qs` `qa` `rb` `sf` `vs` `mv` `mo` `mh` `pp` `cq` `cp`; everyone must update); tagged `v1.7.0` |
| `1.7.1` | fixes after the first evening of real play: the helper works only while the game runs and comes back when it ended, farmhands no longer get stuck in the bed or a corner, the title's buttons fit, Escape everywhere, inviting from the journal, who can join, logs kept by themselves; updates install themselves, before the game starts with a line in Steam's launch options; the menus fit at 720p and 1440p and work with a controller; no F9; a farmhand's bag kept with the farm, special monsters and side rooms the same for everyone, the other players on the map (wire change: `MT_PROTO` 32, new game messages `bg` `va`, new fields in `mv` `an` `tq` `id`; everyone must update); tagged `v1.7.1` |
| `1.7.2` | fixes after the second evening of real play: the shipping box opens for farmhands, things on a table are drawn for the others, farmhands get the story's tools, a friend's farm is found without an invitation (the companions ask each other), no messages on the left about hosting and sharing, pages swap without fading (no wire change: plays with `1.7.1`) |
| `1.7.3` | the password can be set and a farm picked with the mouse on the title (the hidden Continue button took those clicks), the host's pause is gone, no player limit, the night can start when most are in bed, who joins at the host's summary gets the farm at once, a new farmhand is saved at once, "invited only" keeps out who was there before, the helper goes on hosting after it restarts, ripe crops at a season's end no longer doubled, fixes for playing across seasons and years, feed a farmhand puts in a trough counts, animals named and dressed by anyone, no more stutter twice a second on a big farm, an update that cannot go in by itself is told, a quest both players are at is not started again or handed in twice, monsters go on after a lost connection in the mines, weddings and children right when one player is slow, leaves or loses the connection, an animal sold by two is paid once, mounts seen in their colour, the host can kick and ban, anyone upgrades the house, out of health means awake at home the same day, time stands still while everyone has a menu open, crafting that takes time moves the clock for all, the bin pays whoever filled it (separate money), story scenes and quest items only for who is there, the animals' night for everyone (wire change: `MT_PROTO` 34, new game messages `tf` `ko` `hu` `tj` `sr` `ra`, new fields in `an` `ns` `ps` `mv` `hi` `tm` `st` `qs`, `pz` of `tm` no longer sent; everyone must update) |

## Release checklist

1. `tools/gametest.py run --rush` passes. `tools/check-versions.sh` (the three version strings agree; bump `MT_PROTO`
   if game messages changed, `WIRE_VERSION` if companion frames changed).
2. `cargo build --release --locked`, then the scenarios for what changed since the
   last release: `tools/gametest.py run --changed <last tag> --missing --jobs 6 --fps 60`.
   The full suite (`run --jobs 6 --fps 60`, about 25 minutes) only for a new game or MOMI
   version, a change to the messages between games, or a new minor version.
3. `tools/package-mod.sh /tmp/mt-pkg` (fails if the folder or the ZIP carries
   the developer hooks instead of the stub) and `tools/check-gml.sh /tmp/mt-pkg/mt/gml`.
4. README updated for everything players see.
5. Tag `vX.Y.Z` on `main` and push the tag; the release workflow builds and
   publishes.

## Project map

- `mod/mt/gml/`: in-game mod scripts. `mod/mt/mist_scripts/`, `mod/mt/fiddle/` and
  `mod/mt/t2/`: the players' wedding (scene, its settings, what is said).
- `companion/src/`: Rust companion and network/session code.
- `companion/tests/`: real-socket companion integration tests.
- `tools/rig.sh` and `tools/gametest.py`: Linux game test rig and scenario suite. It must use its
  isolated game and save directories; never install test changes into the
  user's live game or modify real saves.
- `README.md`: player-facing install and usage guide, shipped behavior only.
- `DESIGN.md`: the stable decisions: what is being built, why, and the
  constraints. No status or to-do items.
- `AGENTS.md` (this file): how to work on the code: rules, checks, the test
  rig, verified game facts and the message reference. Keep the message table
  in step with the code.
- `tools/playtest.py`: play the rig game step by step (inputs, mouse,
  walking, screenshots, state); `tools/playtest_mcp.py` serves it as MCP
  tools (registered in `.mcp.json`); see `docs/PLAYTEST.md`.
- `docs/MECHANICS.md`: every game system in multiplayer (shared or personal, what the mod does, the
  proof or "untested"). Update its row when a fix or scenario changes one.
- `TODO.md`: the open work in short plain lines: what is wrong, what is missing,
  what is undecided. No instructions, causes or results in it: how to work is here,
  results go in the commit message. Change `DESIGN.md` first if a fix needs a rule
  to change.

## Rules

- Work on `main`. Don't create other branches unless the maintainer asks for
  one.
- Keep game networking in the Rust companion; GML communicates through the
  file bridge.
- Treat farm/world state, the story and the shared quests as host-owned, and
  player inventory, skills, relationships and character identity as personal
  (`DESIGN.md` section 3). Gold is shared by default and recorded
  in the host's save (the wallet ledger, `DESIGN.md` section 6). Verify save/load
  ownership before expanding synchronization.
- Never overwrite an existing guest-save backup on reconnect. The first-join
  backup (`backups/<save name>`) is never deleted. Extra `adopted_*` copies
  made when a save is adopted are pruned to the newest 3 per save file
  (`backups/index.json`); that does not break the rule above.
- Keep the standalone mod ZIP as a convenience. MOMI needs the extracted
  `mt/manifest.toml` folder.
- Keep `companion/Cargo.toml`, `mod/mt/manifest.toml`, and `MT_VERSION` in
  `mod/mt/gml/MtBoot.gml` on the same release version. Bump `MT_PROTO` only
  when wire messages change.
- Avoid new dependencies and generated files unless the task needs them.
- Haiku subagents may use tools, at medium reasoning effort at most. Example
  use: searching the repo or the game's scripts for every call site of a
  function and reporting them as file:line.
- Never run `tools/rig.sh` or `tools/gametest.py` while another agent is
  running the rig, and never call `rig.sh stop` during a run: it kills every
  rig game. The playtest tools (`tools/playtest.py`, the `mistria-playtest`
  MCP server) use the same rig: one of them or the test runner at a time, and
  `stop` the playtest when done (each game holds about 2 GB).
- Subagents never touch the real game folder or real saves.
- Test games never reach Steam. The game connects to the running Steam client by
  itself, and on 2026-12-27 a rig run unlocked achievements on the maintainer's
  account. `rig.sh run` hides the Steam folders from the game (`bwrap`, required):
  never start a rig game another way, and never take that out.

## Useful checks

`tools/check.sh [versions] [gml] [rust] [package]` runs the checks that need no
game, only the parts you name (`gml` takes seconds). The individual commands:

```sh
cargo fmt --all -- --check
cargo clippy --workspace --all-targets --all-features -- -D warnings
cargo test --workspace --all-features --locked
cargo build --release --locked
tools/package-mod.sh /tmp/mistria-together-package-check
python3 tools/lint-gml.py
tools/check-versions.sh   # the three version strings agree
tools/check-gml.sh   # needs MOMI's momi-gml-check; see the script header
```

The game rig requires a local Linux game install and MOMI. Run
`tools/rig.sh setup` before `tools/rig.sh install`; keep all rig data in its
isolated runtime directory. Do not point MOMI or test scripts at the user's
actual game folder.

## Working on the mod

1. Read `DESIGN.md` first. Never install into the real game or touch real
   saves; use `tools/rig.sh` only.
2. The tasks are in `TODO.md`. One task = one commit (or a few) that names it. When it
   is done, delete it there and update its row in `docs/MECHANICS.md`. Tasks under
   "Later" wait until the maintainer asks for them; "Needs real computers or accounts" needs
   the maintainer. A bug
   found on the way that is not fixed at once becomes a new line there.
3. Test first. For each bug: write a scenario for it, run it, see
   it fail for the expected reason, then implement until it passes, then run
   the affected scenarios (before a release see the checklist).
   Before writing a scenario for something players see (a farmhand's unlocks,
   a menu, a building), look at it in the game first with the playtest tools:
   the `mistria-playtest` MCP tools in an AI session (`start`, `walk_to`,
   `mouse`, `look`, ...), or `tools/playtest.py` from the shell
   (`docs/PLAYTEST.md`). Skip ahead with dev commands (`clock`, `tp`, scene
   history, items) instead of playing up to it; use the game's own unlock
   functions so the shortcut matches real progress. `stop` the playtest
   before running `tools/gametest.py`.
4. GML dialect rules that have already cost time (all verified in this game):
   - `mod` and `todo` are reserved words (with `todo` as a name the game does
     not boot, and `check-gml.sh` misses it). `noone` does not exist: use `undefined`.
   - Reading a missing struct field with `.` throws: use `s[$ "field"]`.
   - Every function you call must exist, or the whole mod fails to compile.
     Never call another mod's functions.
   - Top-level code runs at boot with no file IO. Do work in the tick
     (`mt_tick`) or in a hook.
   - All function names start with `mt_` (the mod folder is `mt`; MOMI lints
     this). State lives in `global.__mt` (`__mt_rt()`).
   - Text drawn by hand needs the font palette (`mt_ui_text_begin`).
   - `save_json_file`/`json_stringify` crash on methods and instance refs.
     Send plain structs only.
   - Not every GameMaker built-in exists in this runtime, and the compile
     check cannot tell: a missing one only throws when it runs. Known
     missing: `is_callable`, `filename_dir` (`filename_name` exists),
     `variable_instance_exists`, `buffer_tell`.
     `file_copy` returns nothing: check the file instead.
   - Enum names must exist (`GroundKind.Soil`, not `Tilled`); a wrong one
     crashes the game at boot. Grep the game scripts before using any enum.
   - `instance_exists` is false for an instance that is switched off because it is far
     off the screen; `with` still reaches it.
   - The game destroys a monster that stands off the floor for 30 frames, and counts it as a kill
     (`monster_outside_bounds`): place test monsters on open ground.
   - The game's `interact(node)` reads the drawing instance as `self`: call it through
     `mt_items_use`, or a storage window stays empty.
5. A grid object's identity is its parent's `top_left_x/y`; that cell is often
   not occupied by the object (trees). Use `mt_sync_find_by_root`.
6. Never set `GRID` yourself. Change rooms with a `TaxiItinerary`.
7. Wrap every hook handler body that touches game state in `try/catch` and log
   with `mmapi_warn_rate_limited`. A throwing handler must never break play.
   The same goes for the per-frame steps in `mt_tick`, `mt_world_tick` and
   `mt_players_tick`: each part has its own `try/catch` (`mt_tick_error`), so
   one that throws every frame cannot stop the rest, least of all the sending
   at the end of the tick.
8. After any change to messages between games bump `MT_PROTO` (`MtBoot.gml`).
   After any change to companion/hub frames bump `WIRE_VERSION`
   (`companion/src/proto.rs`). Keep the three version strings equal.
9. Useful checks are listed in `AGENTS.md`. Run them before each commit.

### Reading the game's scripts

The pristine scripts are inside the game's backup archive. Read them in place:

```sh
Z="$HOME/.local/share/Steam/steamapps/common/Fields of Mistria/assets.bak.zip"
unzip -l "$Z" 'assets/gml/*' | awk '{print $4}'                    # list files
unzip -p "$Z" assets/gml/scripts/GameplaySystems/Cycle/EndDay.gml  # print one
```

Scene scripts are in `assets/mist_scripts/`, data in `assets/fiddle/`. Hook
contracts are in the MOMI repository under `docs/MMAPI/hooks/<name>.md`. The
installed hook list is `assets/gml/scripts/mmapi/mmapi_hook_catalog.gml` in the
modded `assets.zip`. Line numbers below are for game v1.0.8; re-grep if the
game has updated.

On a machine without the Steam install (the maintainer's laptop), the only copy
is the rig's:
`~/.local/state/mistria-together-rig/home/.local/share/Steam/steamapps/common/Fields of Mistria/assets.bak.zip`.
Extract into a scratch folder if you need to grep many files; the extracted
files are read-only until you `chmod -R u+rwX` them.

---

## The test rig and scenarios

- `tools/rig.sh` keeps an isolated game copy and per-instance save folders
  (default `~/.local/state/mistria-together-rig`; another folder, for example for
  another game version, with `MT_RIG` and its MOMI with `MT_MOMI`). Never point it at the real
  game or real saves.
- The rig runs `target/release/mistria-together` and only checks that it
  exists, not that it is current: after any change under `companion/`, run
  `cargo build --release --locked` before a rig run, or the scenarios test the
  old companion.
- `tools/gametest.py list [--tag T] [--quick]` /
  `run [name ...] [--tag T ...] [--quick] [--changed [REV]] [--failed]
  [--missing] [--rush] [--list] [--jobs N] [--fps N] [--cold] [--keep] [--players N]
  [--timeout S] [--retries N] [--no-install] [--reinstall]`. It needs
  `target/release/mistria-together`. The rig always uses its own ports (game
  `17777 + 10 * worker`, LAN beacon `27778 + worker`), so it runs beside a
  real companion.
- **Run only what you need.** While working: name the scenario, or
  `run --changed` (the quick tier, the scenarios whose own files, helpers or dev
  commands changed, and the areas the uncommitted sources cover; `--changed main`
  for a whole branch; the mapping is `COVERS` in `tools/gametest/selection.py`),
  `--tag <area>` (repeatable), `--quick` (13 core scenarios with one night), or
  `--failed` (what failed in the last run). `--list` shows the selection
  without running. `--missing` leaves out what has already passed with the
  code it depends on, so a stopped or partly failed run can be finished: a new dev
  command or a changed helper calls only for the scenarios that use it. When the
  full suite is needed: release checklist, step 2.
- **The games run four times as fast** (`--fps 240`) if the machine has five processor
  threads for every two jobs: the game counts in frames, so a night takes 6 s instead of 15.
  The network and the companion keep real time, so a frame-counted wait of the mod is
  shorter against them than for players. A scenario that fails is therefore tried again at
  the game's own speed (60); one that needs it says `FPS = 60`. Before a release run
  with `--fps 60`: `--missing` then does not count what only passed at the fast speed.
- **The rush: the whole game and its mechanics in 2 to 2.5 minutes:** `run --rush`. Run it
  after every change to the mod. 18 chapters side by side: the main story, every town and
  crown quest, a year with its festivals, every place and every eleventh mine floor, every
  object and item (`full_*.py`), and about 50 of the ordinary scenarios played one after the
  other on the same farm (`full_do_*.py`: items, chests, farm, animals, mines, players,
  progress, money). It names the mechanic that broke. It takes 7 pairs of games, about 45 GB
  of free memory and 20 processor threads; with less it runs fewer at a time and takes longer.
  Scenes are skipped and nothing is walked, so it finds what goes out of step or crashes,
  not what looks wrong or feels bad. Not in it: joining, reconnecting, the menus, bad
  connections, three players: those have their own scenarios (`--changed`).
  To put a scenario into it, add its name to the `PARTS` of a `full_do_*.py`. It then gets
  players who are connected already (`SharedSession`) and must work whatever was played
  before it; the dev command `tidy` empties bags and closes menus in between.
  `week_together` (by name) is the other way round: random play with the game's own keys.
- A run leaves 10 GB of memory to the rest of the computer (it lowers `--jobs` for that) and
  does not start with less than 2 GB of disk free. Rig games write no crash dumps.
- Games are **kept running between scenarios** and reset by the dev command
  `reset` (back to the title, new companion, saves and `mod_data` deleted, the
  mod's state cleared): about 2 s instead of a 20 s boot. A failed scenario's
  games are always stopped. A game that has grown past `MT_RIG_MAX_MB` (3300)
  is replaced (a fresh game already holds about 2.4 GB and settles near 2.8 GB, so the limit is 3300). The longest go first. Scenarios run in groups by player count: two players, then
  one (the second game waits in the pool), then three, which reuse the same
  games (on 8 GB the third lives in zram swap). Rig games are the first the kernel kills when memory runs out. `--cold` boots every scenario afresh; use it when
  a failure might come from state left behind, and add `FRESH = True` to a
  scenario that must have new processes. New per-run state in `global.__mt`
  must be added to `mt_dev_reset` (`MtDev.gml`).
- The mod is only reinstalled into the rig when its files changed.
- `--jobs N` runs N scenarios at once, each worker with its own games and
  ports. Each game uses 2.4 to 3 GB of memory and a core or more: on an 8 GB
  machine use 1 job. `rig.sh stop` kills every rig game: never call it while a
  run is going.
- Output of a parallel run is kept per scenario in `<rig>/logs/<name>.log`.
  Every run prints the slowest scenarios at the end.
- `run --shuffle SEED` runs the scenarios in a random order within each group
  of warm games, to find state that one leaves for the next.
- The runner refuses to start while a rig companion or game from an earlier,
  killed run is still running (a leftover game makes the next boots swap and
  time out); `rig.sh stop` removes them.
- `MT_RIG_LAG=0.08,0.08,0.05` puts a poor internet connection between the
  games in `connect()` (one-way delay and jitter in seconds, share of packets
  lost; `tools/gametest/lagproxy.py`). Scenarios that measure time closely can
  fail with it. `lag_play_together` always uses one; `spike_lag` (by name)
  measures how smoothly the other player is drawn over five connections.
- The screen is 960x540, which gives the menus as much room (480x270) as 1080p.
  720p and 1440p give 427x240: a scenario with `SIZE = "854x480"` (and `FRESH`) runs
  there, or any with `MT_RIG_SIZE`. After a change to a page run `menus_by_mouse`,
  `menus_by_mouse_720p` and `menus_by_controller`, and look at their pictures in
  `<rig>/screenshots/mouse/`.
- `MT_RIG_PHASES=1` prints each scenario's setup and connect time and each
  game's memory, and why a pooled game was replaced.
- Each scenario file defines `NAME`, `TAGS` (its area: `night`, `wallet`,
  `items`, `mines`, `farmhand`, `clock`, `menu`, `progress`, `scene`, `sync`,
  `smoke`, `unit`, `spike`, `fuzz`, `full`), optional `QUICK = True` (in the quick tier),
  optional `FPS = 60` (see above),
  `PLAYERS`, optional `SETUP = "farm"`, optional `MODES`, optional `HOSTING` (settings to host with, for example
  `{"wallet": "separate", "mines": False}`; the default shares both), optional
  `CUSTOMIZE = True` (new farmhands get the character-creation screen; it is
  skipped otherwise), optional `THROWS = True` (it makes a step of the mod fail on
  purpose; any other scenario fails if a step did), and `def run(session)`. Helpers live in
  `tools/gametest/__init__.py`: `Game.cmd/state/wait`, `session.connect()`
  (the host hosts, guests join as farmhands from the title), `join_farmhand`,
  `until`, `expect`, `expect_equal`, `expect_same_world`.
- Prefer waiting on real state (`until`, `Game.wait`, `settle`, `teleport`,
  `_wallet.bin_baselined` / `bin_same` for the shipping bin) over
  `time.sleep`; keep fixed windows only for "nothing must happen" checks and
  pace measurements, as short as the thing they guard (a second payment or a
  dropped copy shows within about a second; a snapshot is asked again after
  10 s). Start a quest with `quest_start` instead of playing the scene that
  starts it, unless the scene is what is tested.
- `Game.log()` reads the game's output, which can reach the file late and
  whose warnings are rate limited: check state instead where you can (a
  failed tick step is counted in the state's `tick_errors`).
- Dev commands are implemented in `mod/mt/gml/MtDev.gml` and only work with
  `MISTRIA_TOGETHER_DEV` set. Two kinds:
  - *Shortcuts* that set a session up directly, for scenarios not about the
    menus: `session_host` (optional `password`, `wallet`, `mines`),
    `session_join {addr}`, `session_off`, `friend_add`. They call the same
    functions as the screens (`mt_host_begin`, `mt_menu_set`).
  - *UI driving*, which presses real buttons: `ui_open {page}` (`join`,
    `host`, `panel`, `journal`), `ui_page` (the open page's id and the labels
    of its buttons; `text:` entries are plain lines), `ui_tap {label}` (exact
    label, else the first that starts with it), `ui_type {text}` (answers the
    open text input), `ui_escape` (the Escape key; wait for `open` in `ui_page`
    first, a page takes no keys while it opens), `journal_button` (the journal's
    Multiplayer button). Every screen registers its buttons through
    `mt_screen_button` / `mt_popup` / `mt_text_input` (`MtScreen.gml`): use
    them for new screens, or the rig cannot press them. `fake_steam {steam}` stands in
  for the companion's Steam answer in the menus; the rig runs companions with
  `MISTRIA_TOGETHER_STEAM=off`, so no test ever uses the player's Steam account.
  Everything between the helper and Steam is tested without the game in
  `companion/tests/steam_sessions.rs` (a stand-in Steam library, two helpers, a
  pretend game process named by `MISTRIA_TOGETHER_GAME_PROCESS`).
  Release packages replace that file with
  `tools/MtDev.release.gml`.
- A failed scenario's logs and `dev_state.json` are copied to
  `<rig>/failures/<scenario>/`.
- CI cannot run the game: it runs `cargo` checks, `tools/lint-gml.py`,
  `tools/check-gml.sh` (compile only) and `tools/check-versions.sh`. Pure GML
  logic (`mt_night_all_ready`, `mt_money_split`) is only checked in the rig
  (`unit_pure_logic`).

## Verified game facts

Checked against game v1.0.8 scripts. Paths are under `assets/gml/`.

### Day end
- Bed: `scripts/GameplaySystems/Data/Grid/GridActions/Interact.gml`.
  `interact(node)` at `:90`; bed interactable test at `:72`
  (`node.prototype.bed_kind != undefined && requirements_pass(Requirement.Sleep)`);
  popup `popup_creator("misc_local/bed", "misc_local/go_to_sleep")` at `:697`;
  on yes sets `ARI.last_bed_used` (`:708`) and calls
  `MIST.request_scene("sleep")` (`:724`).
- Scene end: `scripts/GameplaySystems/Mist/Mist.gml` `clean_up_scene` (`:603`);
  if the scene has `ends_day` (`:926`) it sets `ARI.end_of_day_status` when
  unset and calls `end_day(true, ...)`.
- `end_day(spawn_eod_menu=true, held_point_of_interest)`:
  `scripts/GameplaySystems/Cycle/EndDay.gml:2`. Runs `MIST.on_end_day()`,
  feeds animals, applies sprinklers, then spawns `Menu.Eod` (`:96`) once no
  scene is running. Every day-ending path goes through it. There is no hook
  that can cancel it.
- Summary: `scripts/UI/Anchor/Menus/EodMenu.gml`. `init` (`:28`) stops the
  clock (`:60`), sets `ARI.end_of_day_sequence` (`:70`), sells the bin
  (`:96`). `end_sequence` (`:938`) calls `new_day()` (`:946`), `save_game`
  (`:951`), then wakes the player.
- `new_day()`: `scripts/GameplaySystems/Cycle/NewDay.gml:3` =
  `new_day_non_grid()` (`:14`, calendar, `CLOCK = new Clock()` at `:49`,
  weather from forecast, request board, restores stamina/health/mana) +
  `new_day_grid()` (`:230`, seeded at `:232` with `Game.unique_identifier +
  get_days(CALENDAR.time)`).
- Passing out: `scripts/Player/pass_out.gml:1` (`pass_out(faint)` -> zero
  stamina -> `end_day()`). 2:00 check: `objects/characters/obj_ari.gml:1383`
  `should_faint` (fires at `CLOCK.time >= hours(26)` unless
  `ARI.end_of_day_status` is set or a room change is running). Death:
  `should_die` (`:1421`) runs the `dying` scene (`:1461`), which ends the day.
- Hooks: `player.pass_out` fires right after `end_day()` inside `pass_out`;
  `player.died` fires right after the dying scene starts; `game.new_day`
  fires inside `new_day()` before the autosave; `ui.menu_opened` ctx is
  `{ menu, kind }` and fires right after the menu is spawned.

### Time
- `scripts/GameplaySystems/TimeSeasons/Clock.gml`: `jump(time)` (`:15`, also
  moves townspeople and the pet, refuses to go backwards), `set_time` (`:41`),
  `update` (`:56`): `side_buffer += GAME_SECONDS_PER_FRAME * !game_paused() *
  !time_stopped` (`:58`). The `clock.time_advance` filter replaces that
  per-frame amount.
- Pause flags (`scripts/Pause.gml`): `CUTSCENE`, `WINDOW`, `MENU`;
  `game_paused()` is true if any is set. Menus set `MENU` only when their
  definition says `pause = "main"`.
- Callers of `CLOCK.jump` in normal play: timed recipes
  (`scripts/GameplaySystems/Recipe.gml`), scene `end_time_jump`
  (`Mist.gml:944`), oversleep in `wake_up_sequence`
  (`scripts/GameplaySystems/Player/AriUtils.gml`). The other callers are the
  debug console and the game's own test suite.
- A new `Clock` is created every morning, so anything wrapped on `CLOCK` must
  be re-applied.

### Money
- `ARI.gold`; `set_gold` (`Ari.gml:349`), `modify_gold` (`:362`, fires
  `player.gold_delta`, value = signed delta, return `0` to cancel).
  `serialize_stats` (`:603`) writes gold, essence, renown, health, stamina.
- Shipping: `shipping_bins()` (`Ari.gml:1156`), `sell_shipping_bin_items()`
  (`EodMenu.gml:975`).

### Saves
- `save_game(path)`: `scripts/Serialization/SaveGame.gml:1`; sections written
  at `:262-268`: `header`, `gamedata` (calendar, clock, weather, world facts,
  scene history, museum, mine depth, farm expansion, pet), `player`
  (character, inventory, stats, perks, recipes, house decor and upgrade,
  marriage), `npcs` (heart points and state per townsperson), `quests`,
  `game_stats`, `date_photos`, plus one file per location grid and the farm
  terrain buffer. Hooks: `game.save_guard` (veto), `save.game_saving`.
- Path: `exact_save_path(game_ident, is_manual, save_ident)`
  (`scripts/Serialization/Serde/SerdeUtils.gml:8`) ->
  `saves/game-<ident>-autosave.sav`.
- Identifier: `LoadState.New` picks `irandom(I32_MAX)`
  (`scripts/Serialization/LoadState.gml:15`); `Game.unique_identifier` takes
  it from the load state.
- Loading replaces the whole game from one file; there is no function that
  loads only the player section.
- Entering a game from code: `Setup.enter_game(LoadState.New({...}))` or
  `Setup.enter_game(LoadState.Load(bundle))` (see `MtDev.gml`
  `mt_dev_autostart`, which already does both).

### Shared progress
- Museum: `register_item_to_museum(item_id)` (`scripts/Museum.gml:106`),
  `donate_item_to_museum` (`:112`, fires `museum.donate_item` first).
- Mines: `MAXIMUM_REACHED_DUNGEON_LEVEL`; `enter_dungeon(start_floor, ...)`
  (`scripts/GameplaySystems/Dungeon/enter_dungeon.gml:2`);
  `create_dungeon_itinerary` (`:90`) and floor building use unseeded random
  numbers. Hook order: `dungeon.runner_created`, `dungeon.floor_enter`,
  `dungeon.room_build_begin`, build, `dungeon.floor_built`.
- Daily generation seeded by the game identifier: `new_day_grid`, request
  board, shop stock. Unseeded: weather forecast (synced by the host), lost and
  found, wild animals.
- Dropped items are not saved; they are kept per grid in `lost_items` between
  visits.
- `object.chest_open_guard` and `items.chest_opened` are about treasure
  chests and chest items, not storage chests. Storage uses `Menu.Storage`.

### Shared state: where it lives
- Museum (`MUSEUM_PROGRESS`), deepest mine floor (`MAXIMUM_REACHED_DUNGEON_LEVEL`),
  farm expansion, pet: `gamedata` section of the save, i.e. the world.
- The T2 "world facts" store (`T2R.read_world()`) is NOT only world state: it
  also holds gold, essence, health, NPC relationship statuses and birthdays
  (`scripts/.../T2R`). Never copy it wholesale. World unlocks are shared by
  re-fulfilling the world mods' own requirements with `fulfill_requirement`
  (scene history, named facts, quests), skipping gold/item requirements.
- Animals: `has_been_pat`, `has_eaten` on each `Animal`; synced by polling
  `get_all_animals()` once a second.

### Found while building

The early spikes (bed override, summary hold, clock wrap,
save identifier, ...) are manual scenarios `tools/gametest/scenarios/spike_*.py`
that run the scenarios answering them; run one by name. Their facts not
written elsewhere:
- The dungeon itinerary is NOT controlled by `random_set_seed`; the host
  sends it, and floor layouts are reproduced by seeding at
  `dungeon.room_build_begin`.
- The first `modify_gold` during the summary is the bin payout; the
  `player.gold_delta` filter can cancel it.
- The mod's sidecar save `mod_data/mistria_together/saves/<ident>.json`
  round-trips and is absent for saves the mod did not make.

Found while building the group day end:
- `object.interact` override: the handler gets the node; returning `true`
  claims it (vanilla popup does not appear), `undefined` declines.
- The overnight summary's button is `ANCHOR.get_menu(Menu.Eod).next_day_button`
  (`is_unlocked()`, `lock()`, `unlock()`). It is created about 240 frames
  after the menu opens, so it must be locked from the tick, not from
  `ui.menu_opened`. Tapping it from a test: `ANCHOR.tap_node(button)`.
- During the summary the player object does not exist (`mt_in_world()` is
  false). Per-frame night logic therefore runs outside the in-world tick, and
  the companion's "ready" flag means "a save is loaded", not "in world"
  (otherwise the session drops at every day end; fixed in `MtIpc.gml`).
- Compare world digests on the farm. (Found then: houses were per player.
  Since then the house is the host's and shared, DESIGN section 2;
  `mt_sync_grid_shared` shares every location but unshared mine floors.)

Found while building the 1.5 menus (UI spike):
- The game's Settings screen (`SettingsMenu`) takes an extra category after it
  opened: from `ui.menu_opened`, `create_category(key, open_fn, icon)` adds a
  list entry; set `text_label.set_text(...)` because the key is looked up as
  `misc_local/<key>`. Rows are `option_scroller.new_element(42)` with a text
  and a `spr_ui_button` nine-slice, as `SettingsMenu.button` builds them.
- A popup made with `ANCHOR.spawn_menu(Menu.Popup)` can be widened before
  `add_title`; `create_button(label, cb, args, undefined, undefined, false)`
  then `set_align(Center, TopIn)`, `set_y`, `set_x`, `set_width`,
  `remove_glyph()` gives rows and side-by-side buttons (tabs). The game only
  spaces two short popup buttons itself.
- `text_input_popup` never calls back with an empty text: offer "Remove" as a
  button instead of "leave empty to clear".
- `Setup.load_menu_data` (built at the title) has each save's `name`,
  `farm_name`, `calendar_time`, `path` and `load_bundle`: the Host tab lists
  farms from it.
- Config keys are dropped by rebuilding the config struct, not by raising
  `MT_CONFIG_VERSION`: `mmapi_config_read_valid` returns `{}` for another
  version, which would wipe the player's friends.

Found while building the session clock (no separate spike needed):
- Wrapping works: `CLOCK.jump = method(CLOCK, fn)` with the original kept in
  `CLOCK.__mt_jump`; re-applied each tick when the marker is missing.
  Verified by `clock_no_skip`.
- The `clock.time_advance` filter returning `0` stops the local clock fully;
  setting `CLOCK.time` directly each frame keeps it on session time.
- Location ids are strings such as `farm` and `player_home`.

What it costs, to compare against (new farm): 0.35-0.5 ms a frame, the signature
scan 1.3-1.5 ms every 40th frame, 13 ms on entering the farm. The host builds a
snapshot in 5 ms slices, only the farm in one go (50-110 ms: its terrain code changes
live map tiles). A farmhand builds the places beside the old world, 5 ms a frame (single
frames up to 50 ms: one place other than the farm is built in one go), and swaps them in
at once: 40 ms, 80-120 ms with a very big farm (`spike_big_farm`). In one go it was
0.4-0.6 s. The helper looks for files every 3 ms, the game writes about 20 a second.

Traps for some open tasks:
- Sending small messages before a world transfer lets a change overtake the snapshot
  that lacks it (animals and museum have no `ws` check).
- Letting chat overtake a world on a slow line: a farm is 80 KB packed (0.6 s at
  1 Mbit/s), and the system's own send buffer holds all of it.
- The game holds a paused monster's picture still by setting its speed to 0 and keeping
  the real one in `image_speed_backup`: read that one first.

## Message reference

Game-to-game messages (`t`). Keep this table in step
with the code; `tools/lint-gml.py` checks that every type has a handler.

| t | From -> to | Reliable | Phase | Meaning |
| --- | --- | --- | --- | --- |
| `hi` | any -> all | yes | shipped (+`fh` in 1.4) | name, farm, appearance; `fh` = the farmhand id (empty for the host); `run` = the sending game process (1.6); `hk` = the host's farm key, pinned by a farmhand (1.6.1); `gv` = the game's version and `mods` = the other MOMI mods and versions (1.6.2): a farmhand leaves on a host with another `gv`, a different `mods` only warns; `pl` = 1 while this game still has a shipping share to pay itself (1.6.2); `pid` = the id of this player's helper, for a ban (1.7.3) |
| `p` | any -> all | no | shipped (+`q` in 7, +`mf` `mox` `moy` `bx` `by` `bs` `bi` `px` `py` `ps` `pi` `pf` in 1.6.2) | pose; every step to players in the same place, to the others twice a second and on a room change (1.6.2); while riding `mf` = the mount's frame and `mox` `moy` = how much higher the rider sits; while a bobber is cast `bx` `by` = where it lies, `bs` `bi` = its sprite and frame; `ah` = 1 while its animation waits on the last frame, `az` = 1 while it stands still (1.6.2); with `h`, `hn` = the sender's `send_interval`; `fg` = 1 while the sender breathes fire (the others glow its copy); `px` `py` `ps` `pi` `pf` = the sender's pet (position, sprite, frame, facing) when it has one out, `pl` `pli` = its coat palette (sprite and index), which the other game applies through a renderable; `l` empty = this player is at the overnight summary, in no place (1.7.3) |
| `ps` | any -> all | yes | shipped (+`mn` `mt` `s` in 1.6.2) | held item, tool, attachment; `s` = the frame it changed, drawn with the pose of that frame; while riding `mn` = the mount's sprite and `mt` = its front part, drawn under and over the rider on the other copy; `pz` = 1 while the sender's game is paused: its monsters go to another player (1.7.1); `ml` `mli` = the mount's colour palette and index, `mc` `mtc` = what it wears, behind and in front (1.7.3) |
| `tm` | host -> all | yes | shipped, changed in 1 and 8 | calendar, session time, weather; `us` = 1 while the weather comes from a spell, which a guest copies without watering (1.6.1); `fb` = the host's "can burn fruit trees" setting, which a guest takes while in the session (1.6.2); `hs` = 1 while time stands still because every player has a menu open (1.7.3) |
| `wreq` | guest -> host | yes | shipped | ask for a snapshot |
| `wa` | guest -> host | yes | 1.6 | a snapshot was applied; `ws` = the newest change it held. The host sends every newer change again, and every hung date photo with its picture (`wo` with `dp`; 1.6.2) |
| `wo` `wd` `wt` | guest -> host -> others | yes | shipped, changed in 1.5 (+`dp` in 1.6.2: a hung date photo's picture, `photo` `npc` `timestamp` `date`) | object put, object removed, soil cells; the host numbers them (`n`), a guest sends the last number it saw (`b`), and a stale change is answered with the host's version; `k` = 1 on a `wd` = it was a tree, which can share its root cell with grass (1.6.2); `iv` on a `wd` = what fell out of a chest, for a player who has it open and had just changed it (1.7.3) |
| `nr` | any -> host | yes | 2 | ready / not ready / held; `d` = the sender's calendar day: one held at the summary of a day that is over for the host is let go (1.6.2) |
| `ns` | host -> all | yes | 2 | ready list; `soon` = 1 most are in bed and the host lets that do: the night starts in 20 s (1.7.3) |
| `ng` | host -> all | yes | 2 (+bin in 4) | night starts; `late` = 1 only lets go a farmhand that came back after that night, and says nothing about money (1.6.2) |
| `gd` `gx` `gb` | see 4B | yes | 4 | shared wallet: spend/earn (guest -> host), refused, balance (host -> all) |
| `gm` | host -> guest(s) | yes | 4, changed in 1.4 | wallet `mode` and this farmhand's `gold` from the ledger (on its first `hi`, and on a switch). No `gold`: the host does not know it yet, report with `gr` at once. `cr` `cd` = the shipping share just added to `gold` and its night (1.6.2). `sq` = the last `gd` (its `q`) of this game process that arrived: the farmhand sends the later ones again (shared mode, 1.6.2). `dup` (1.6): this farmhand is already playing, leave |
| `mu` `md` | any -> all | yes | 5 | museum donation, mine depth |
| `an` | any -> all | yes | 5 | animal care state; the host also sends it (and `dc`) to a guest that applied a snapshot, for what changed since it was built; `hp` = heart points (1.6.1); `bt` `bw` = a breeding treat was given, and the partner's idx or -1 (1.6.2); `o` = 1 let out, 0 brought in (1.6.2); `go` = 1 it was outside today, `gh` = the hearts it got for that (1.7.1); `ft` = its ribbon of the Animal Festival (1.7.3); `nm` `co` = its name and what it wears (1.7.3) |
| `id` `ic` `cg` `cd` `ix` `il` | see 6 | yes | 6, 7 | dropped items (announce, claim, granted, denied, gone, list); `id` has `o` = the root of the object it fell out of, with a third number for a felled tree (1.7.1); the host takes it back (`ix`) when somebody else had already broken that object |
| `kl` `kg` `kd` `kr` | see 6 | yes | 6 | chest lock (request, granted, denied, release) |
| `bg` | guest -> host, host -> guest | yes | 1.7.1 | a farmhand's bag `b` (`inv` `armor` `lost` `renown` `mail`), into its ledger entry in the host's save; `m` = the calendar day it was sent in the morning of. On its first hello the host answers with the world's id `w`, the `b` it has and `o` = the night of an unpaid share: the farmhand takes that bag |
| `gr` | guest -> host | yes | 4, changed in 1.4 | own gold `g` and farmhand id `fh`, into the host's ledger (separate mode; in shared mode only a farmhand's first report counts, and joins the pool); `pd` = the night whose shipping share it was last paid (1.6.2): the host then forgets what it noted as `owed` in the ledger |
| `wu` | host -> all | yes | 5 (+`sc` in 1.6.2) | unlocked world mods; `sc` = the unlock-only story scenes the host has seen (DESIGN section 3) |
| `wg` | guest -> host | yes | 1.6.1 | world mods this guest unlocked, sent after its first `wu`; the host fulfills them |
| `mq` `mr` | guest -> host, host -> guest | yes | 1.6.1 | a late arrival asks for the removals on its mine floor; the host answers with their roots; `mr` also has `o` = treasure chests already opened there (`wo` messages) and `d` = the monsters already dead (1.6.2) |
| `mi` | host -> all | yes | 8 | the day's mine rooms; `k` = the host's Treasured (`tr`) and Fantastic Finds (`ff`) perks and Void Sight (`vs`) that morning, with which every game builds the floors (1.6.2) |
| `mk` | any -> all | yes | 1.6.2 | a monster of a shared mine floor was killed (`f` floor, `i` its number among the floor's monsters, which each game numbers by kind, then position: not by instance id, which differs between games); the others remove it without its drops, and a player who comes to the floor later is told too |
| `ft` | any -> all | yes | 1.6.2 | the beach fish trap changed (`ts` bait time or -1, `r` rarity or empty); the host also sends it to a newcomer and every morning |
| `bq` | guest -> host | yes | 1.6.1 | a guest pressed Build on a construction site with its materials in (`g` grid ref, `b` blueprint id, `x` `y` site top-left); the host re-checks and finishes the building, or answers `bn` |
| `rg` | guest -> host | yes | 1.6.2 | town rank: `r` = the renown this guest's game gave it today apart from the shipping bin, sent at the summary. The host adds `r`, and ignores it when ranks are separate. A joining farmhand's own rank does not raise the farm (DESIGN section 3; the `top` field was removed in `MT_PROTO` 18). Sent again after a lost connection until `rt` confirms it; the host counts one per farmhand and day `d` (1.7.1) |
| `rt` | host -> all | yes | 1.6.2 | the farm's town rank `r` (renown with tonight's pending entries); a guest below it is raised with `ARI.modify_renown`. `k` = 1 confirms this guest's `rg` is in it (before that the guest does not catch up). Not sent when ranks are separate |
| `ch` | any -> all | yes | 1.6.2 | a chat line `m` (up to 80 characters) typed in the Multiplayer panel; shown as a toast and kept (last five) in the panel; one line a second per player |
| `ms` | any -> all | yes | 1.6.2 | the townspeople this player is engaged or married to (`n` = npc ids), sent when it changes and to a newcomer; the host adds `o` = those of players who have left; the romance choice in a conversation with one of them is locked for the others (`dialogue.romance_prompt_guard`) |
| `pk` | guest -> host | yes | 1.6.2 | the ranching perks this guest has (`p` = perk ids); while the overnight summary shows, the host also holds the ones any online player has, so the shared animals' night counts them, and gives its own back at the new day (before any save) |
| `tq` `tg` | guest -> host, host -> guest | yes | 1.6.2 | a guest wants to shake a Tesserae Tree (`g` grid ref, `x` `y` its top-left); the host answers `tg` with `ok` = true if the tree was ready, and marks it used at once. The guest shakes only on `ok`, so one ready tree gives its coins once. `got` = 1 (with `day`): it shook, sent again after a lost connection; without it the host makes the tree ready again when that guest leaves; `got` = -1: it could not (somewhere else by then), ready again (1.7.1) |
| `aa` `ar` | guest -> host -> others, host -> all | yes | 1.7 | an animal was bought (`a` its save data, `w` its building's `dyn_index`, -1 daycare) or sold (`i` its idx) |
| `ax` | host -> guest | yes | 1.7 | no room for the animal `i` this guest bought: it is taken back and paid back; `s` = 1: somebody else had sold it a moment before, so this guest gives its price back (1.7.3) |
| `tf` | guest -> host, host -> all | yes | 1.7.3 | feed in the trough of building `w`: a guest's `a` = `[place, item]` it put in; the host answers all with `l` = what lies there now (of day `c`), and the giver with `b` = what had no place left and comes back |
| `de` | guest -> host -> others, host -> all | yes | 1.7 | the wallpaper `w` and flooring `f` of the house room `r`; the host sends it back to the sender too when two changed the room at once |
| `st` | any -> all | yes | 1.7 | a story scene began (`i`): play it too, when free. `w` = the place it began in: only players there play it, without `w` everyone (1.7.3) |
| `sr` | any -> all | yes | 1.7.3 | the scene `i` is over: who was elsewhere gets what came of it; `f` = the story facts |
| `ra` | host -> all | yes | 1.7.3 | what the animals' night before day `d` gave the host: `x` ranching experience, `v` coats and `c` clothes as `[kind, name]`; a guest takes it in place of its own night's |
| `ko` | host -> guest | yes | 1.7.3 | you are out: `b` = 1 banned, 0 for now |
| `hu` | guest -> host, host -> all | yes | 1.7.3 | house upgrade: a guest's `b` = what it bought (`size`, `upper`, `look`, `farm`), `l` the level, `n` its number; the host tells all `s` size, `u` upper floor, `v` look, and the buyer `n` with `ok` (0: it is paid back) |
| `tj` | guest -> host | yes | 1.7.3 | this guest made something that takes `d` game seconds: the shared clock moves on by it |
| `qs` | any -> all | yes | 1.7 | a shared quest `q` is at stage `s` (-1 = done); `w` = where the sender was and `i` = the scene it came of: only who was there gets its items (1.7.3) |
| `qa` | host -> guest | yes | 1.7 | where the farm is: quests `q`, seen scenes `sc`, story facts `f`, story on `e`, one town rank `r`, the board `b`, what lies at the seals `se`. Taken once, when joining |
| `se` | guest -> host, host -> all | yes | 1.7.1 | offerings at the seal `s`: a guest's `d` = what it just gave; the host answers all with `l` = what lies there now, and the giver with `ok` = 1 and `b` = what was too much and comes back |
| `rb` `sf` | host -> all | yes | 1.7 | the request board of day `c`, every morning and when it changes; the story facts about Caldarus and Seridia |
| `vs` | host -> all | yes | 1.7 | the villagers' schedules (`l` by npc id) of day `c` |
| `va` | host -> all | yes | 1.7.1 | what villagers do where they are, by npc id (`l`), of day `c`: `[routine, activity, place, x, y, pose, until]` (x -1: no spot of its own, until -1: still walking there); sent for each new pick, and all of them to a newcomer |
| `am` | any -> players in the place, any -> all | no, yes | 1.7.1 | where the animals of place `k` are, from the one player there whose game moves them: `l` = `[idx, x, y, animation, way it looks]`; reliably to all: `h` = the animal in the sender's arms, `d` = put down at `x` `y` of `k` |
| `mv` | any -> players on the floor | no | 1.7 | monsters this game thinks for: `[number, epoch, x, y, z, sprite, frame, direction, receiver status, health]`; `f` floor, `s` the frame; for a rock stack, a mimic and one that came out of another (number 1000 and up) also `[state, kind, stack]`; `p` = what this game's monsters threw: `[number, x, y, sprite, frame, angle, depth, alpha]`, only drawn by the others (1.7.1); a lava cat has state and kind too, and how much of it is stone (1.7.3) |
| `mo` | any -> all | yes | 1.7 | monster `i` is player `o`'s from now on (`e` = epoch, the higher one counts) |
| `mh` | any -> all | yes | 1.7 | monster `i` lost `d` health; never to death, that is `mk` |
| `pp` | any -> pet's owner | yes | 1.7 | the player petted the owner's pet; its hearts count once a day |
| `cq` | any -> any | yes | 1.7 | a couple, `k`: between the two `ask` (marry me), `child` (have a child), `no` (`w` = 1: cannot answer now), `kiss`, `look` (`l` = what they wear at the wedding); to the host `yes` (`w` = who asked; answered with `no` `w` = 2 when it is too late), `day` (`d`), `wed` (the wedding plays, on day `d`), `childyes`, `kid` (`c` = the named child), `where` (`i` `w`: carried or in the cradle), `end`; from the host `born` (name the child) |
| `cp` | host -> all | yes | 1.7 | the farm's couples `l`: `a` `b` who (`host` or a farmhand id), `an` `bn` names, `d` wedding day (-1 not picked), `m` = 1 married, `due` a child's day or -1, `k` children |
| `bn` | host -> guest | yes | 1.6.2 | the host could not finish a guest's building; `r` = the reason (`materials missing`, `no site`, ...) |
| `dc` | guest -> host -> others, host -> all | yes | 1.6.1, changed in 1.6.2 | an animal moved: `i` animal idx, `w` where (-1 daycare, else the building's `dyn_index`); receivers move it the game's way. A guest's carries `f` (where it was); the host applies it only from there and if it fits, passes it on, or answers the guest with where the animal is |

System messages from the companion (`from = -1`): `welcome`, `join`, `leave`,
`bye`, `stat`, `blob`, `coming` (part of a world has arrived).
