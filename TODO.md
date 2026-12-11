# To do

What is still open, in the order to do it. Everything that was finished is
in git history: the reviews N, R, V, X and Y and their fix passes are in
`HANDOFF.md` up to commit `2628117` (`git show 2628117:HANDOFF.md`).

## How to work from this file

- One item is one commit (or a few); the commit message names it.
- Scenario first: write the test, see it fail for the expected reason, then
  fix, then run the affected tag (`tools/gametest.py run --tag <area>`). Run
  the full suite before a release.
- Rules go in `DESIGN.md`, facts about the game in `AGENTS.md`, the state of
  each game system in `docs/MECHANICS.md`, open work here.
- When an item is done, delete it here and update its row in
  `docs/MECHANICS.md`. No running status log.

## Release

- **1.6.2** is on `main`, not tagged (Y1 build refusals, Y2 daycare races,
  Y3 the key notice, the Windows CI fix, `MT_PROTO` 15), and the fixes of
  items 1 (farmhand unlocks, `wu` field `sc`), 1b (items in empty rooms), 1c (one shared fish trap, message `ft`), 1d
  (expansion entry), 1e (treasure rooms) and 1f (breeding treats, `an` fields
  `bt` `bw`), animals let out or brought in (`an` field `o`), 1g (no morning popup over a scene) and 1h (a proposal keeps
  shared chests' rings).
  **Not tagged until every mechanic is checked to work** (maintainer,
  2026-12-11): every `docs/MECHANICS.md` row OK or a gap the maintainer
  accepts, including the manual scenarios, and section 1 done. Tagging then
  still needs the maintainer's go-ahead.
  Full suite on `72f54d2` (with the shared town rank): 169/170 (738 assertions,
  no retries, 67 min); the one failure, `factory_collect_farmhand`, was the
  honey reward landing within the game's 50 px pickup range of a player:
  `place_free` now keeps 10 cells away (it and `apiary_shared`,
  `sprinkler_shared` pass).
  MECHANICS.md checked row by row against that run (2026-12-11): 116 rows, 83
  with scenarios, all passing; the other 33 are personal, by decision or
  known gaps (section 3). The manual `child_farmhand` failed every time:
  reading dev commands every frame (`adb4a77`) let the scene-driving commands
  trip the game's textbox assert. Commands are read every 6th frame again
  while a scene or textbox is open; it passes (501 s), as do the 7 `scene`
  scenarios. `animal_festival_scene` stays manual (section 3; its crash is
  older than that change). Before tagging: the rest of the release
  checklist in `AGENTS.md`.

## 1. Next

- **Town rank: a joining farmhand does not raise the farm** (maintainer,
  2026-12-11; `DESIGN.md` section 3). Remove the `rg` field `top` and the
  host's raise to it; a farmhand below the farm is still raised. Turn
  `town_rank_join` around first: a farmhand with a higher rank joins, the
  host's rank stays, the farmhand keeps its own. Wire change: bump `MT_PROTO`.
  Wait for the maintainer to start it.

## 2. Decisions for the maintainer

- **X50 option (b):** keep story mode on in the farmhand save and skip only the
  world-changing scenes. Would also fix section 1 at the root, but is larger.

## 3. Tests to add (untested in `docs/MECHANICS.md`)

Done 2026-12-09: season change and new year (`season_change`,
`new_year`), festival mornings and announcements (`festival_morning`,
`festival_quests`), the Shooting Star night (`night_festival_scene`), shop
stock (`shop_stock_same`), apiaries (`apiary_shared`), the mines door
(`mines_door_shared`), the Animal Festival entry (`animal_festival_entry`),
town/forage/dig spots after nights (`town_after_night`), Friday night at the
Inn (`friday_inn`), dates (`date_farmhand`), legendary fish
(`legendary_fish_personal`), secret caves (`secret_caves_shared`), mist
sight (`mist_sight_personal`), festival rankings (`festival_ranking`), the Animal Festival judging
(`animal_festival_scene`, now manual: see below), a proposal (`proposal_ring`), a farmhand's wedding and child
(`child_farmhand`); with the
playtest tool: a farmhand's wedding. 2026-12-10: sprinklers
(`sprinkler_shared`), machines emptied by the farmhand
(`factory_collect_farmhand`), a farmhand's request board
(`request_board_farmhand`), the Animal Sprite Statue
(`animal_statue_shared`), the auto feeder (`auto_feeder_shared`). Gap found and fixed:
animals let out by one player stayed in for the other (`animals_outside_shared`).
Gaps found: 1 to 1h, all fixed (2026-12-10). Still to add:

Nothing left from `docs/MECHANICS.md`; add a row and a scenario for any
new system found.

- **Animal Festival judging crashes the game's textbox (`animal_festival_scene`,
  now manual-only).** The scenario now reaches the judging as a player does:
  sleep into Winter 10, enter the host's hen, wait until Josephine stands at
  her podium (`town/af_podium`), talk to her (she explains the festival,
  which the turn-in needs; on a fresh save she must be marked met first),
  turn the quest in and press Start (dev command `josephine`, `popup_close
  index 1`). The scene then starts in both games, and the game stops with a
  textbox error (`TextboxMenu.gml:979` assert or `:1195` "the impossible
  happened", from `Std.gml` `__close_textbox` / `proceed_conversation`).
  **A solo game with no session does the same, 5 of 5 runs** (also with
  slower clicking), and so does the mod as of `1260585`: not the
  multiplayer. Left to find out: whether the booth entry (the scenario uses
  the `festival_enter` shortcut, not the booths) or the textbox driving
  (`textbox_next`) causes it, or the game itself. Check by hand with the
  playtest tools in a solo game first.

## 3b. Known limits (README), not planned

`docs/MECHANICS.md` keeps these as Gap rows; README tells players.

- **Monsters and their drops** are each player's own in the mines.
- **The pet** is the host's; farmhands have none, others' pets are not drawn.
- **Mounts** are personal and not drawn for the other players.

Change one only after the maintainer asks for it.

- **Flaky: `animal_festival_entry`** failed once in a tag run (2026-12-10)
  waiting for the host to be free to play: the host was paused with no menu
  or scene open (`failures/animal_festival_entry`); it passed before and in
  the two reruns after. Find what paused it if it comes back.

## 4. Playtest by hand

`tools/playtest.py` and its MCP server `tools/playtest_mcp.py` are there
(`docs/PLAYTEST.md`). Use them for section 1 and 3 before writing each
scenario: look at what the farmhand sees first. The mouse works (a real
pointer in each game's own display), so tools can aim at a tile.

## 5. Small, open on purpose

- **X5 (perf).** The file bridge polls every 3 ms and the game writes about 20
  batch files a second. Fine on Linux; needs a CPU reading on a Windows
  machine before changing anything.
- **X24 (perf).** Loose items: `mt_items_all`/`mt_items_find` now walk
  `obj_item` once (X2), but the host's restore after a room entry with 200
  items (0.5 s before X2) was never measured again. Measure with the dev
  overlay; fix with a `gid -> instance` map if still slow.
- **X25 (perf baseline).** Sync costs on a new farm: 0.35-0.5 ms a frame, the
  signature scan 1.3-1.5 ms every 40th frame, 13 ms on entering the farm, the
  host stalls 0.55 s per snapshot. A note to compare against, not a bug.
- **X13 (security note).** The hub moves a player's UDP traffic to any address
  that sends a datagram with that player's token. Kept as a note: everyone in
  a session is trusted (README).
- **Rig memory (8 GB machine).** Three games booting at once ran the 8 GB
  test laptop out of memory (the kernel killed one: "pN exited while waiting
  for title screen"). The runner now boots them one after another in
  scenarios with three players; the three such scenarios passed after that.
  If a kill shows up again, it is the machine, not the mod.
