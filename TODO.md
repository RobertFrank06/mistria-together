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
  Tagging needs the maintainer's go-ahead.
  Before tagging: the full suite (`tools/gametest.py run`), then the release
  checklist in `AGENTS.md`.

## 2. Decisions for the maintainer

- **Town rank.** Renown is personal: a farmhand starts at rank 0, so Crown
  requests (rank 40) and rank rewards start from zero for them. Keep it, or
  share it like the museum.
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
(`animal_festival_scene`), a proposal (`proposal_ring`), a farmhand's wedding and child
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

- **Animal Festival judging crashes the game now and then
  (`animal_festival_scene`, about 1 run in 3 on 2026-12-10).** About 0.7 s
  after the scene starts, before the test presses anything, both games stop
  with the game's own `"the impossible happened"` (`TextboxMenu.say` in state
  `Translating`, from `ConversationDriver.proceed_conversation`,
  `Std.gml:179`). The mod as of `1260585` (before the 2026-12-10 fixes) does it
  too, so it is not one of those. The scenario starts the scene with
  `MIST.request_scene`, not by turning the quest in to Josephine: first
  find out whether the real way crashes as well (with the playtest tools, or
  a scenario that talks to Josephine) before blaming the mod. A solo game
  with no session, started the same way (without the night first), froze in
  5 of 5 runs, once with the same error: the dev-command start looks like
  the cause, not the multiplayer.

## 3b. Known limits (README), not planned

`docs/MECHANICS.md` keeps these as Gap rows; README tells players.

- **Monsters and their drops** are each player's own in the mines.
- **The pet** is the host's; farmhands have none, others' pets are not drawn.
- **Mounts** are personal and not drawn for the other players.

Change one only after the maintainer asks for it.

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
