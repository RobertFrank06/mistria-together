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
  Y3 the key notice, the Windows CI fix, `MT_PROTO` 15). Held until the
  farmhand unlocks below are fixed; tagging needs the maintainer's go-ahead.
  Before tagging: the full suite (`tools/gametest.py run`), then the release
  checklist in `AGENTS.md`.

## 1. Farmhand unlocks (from the mechanics audit)

A farmhand plays without the main story (X50), and the game unlocks some
things by scenes the player has seen (`seen_cutscene` in
`fiddle/requirements.toml`). The mod shares world mods, which already covers
the Saturday Market, the Deep Woods and the Summit stairs (verified), but not
the scenes that are no world mod.

- **Failing scenario:** `farmhand_unlocks` (manual until fixed: run it by
  name). Host has the scenes, farmhand joins, a night into a Saturday; the
  farmhand's own requirement checks fail for:
  - `collect_essence` (`the_unusual_tree_pt_2`): no essence from morsels, no
    essence counter (`Morsel.gml`, `InfoHudMenu.gml`).
  - `speak_to_statue` (same scene): Caldarus' statue and its perks
    (`obj_dragonshrine.gml`); `use_dragon_shrine` needs `met_npc` caldarus.
  - `opened_mines` (`unlocking_the_mines_pt_2`): ten request board entries and
    a letter.
  - `unlocked_lost_and_found` (`lost_and_found`): the box never opens.
  - Not in the scenario yet, the same cause: `use_water_tablet`,
    `use_earth_tablet`, `use_fire_tablet`, `repaired_dragon_shrine`.
- **Fix idea:** the host sends the scene ids that only open things (a list kept
  in the mod, not the whole history), and the farmhand adds them to
  `MIST.scene_history` without playing them, the way `progress_unlock` shares
  world mods; for the shrine also mark Caldarus met. Write the rule into
  `DESIGN.md` section 3 first. Check that no added scene starts a story quest
  or a letter on the farmhand. When it passes, drop `MANUAL` from the
  scenario and update `docs/MECHANICS.md`.

## 1b. Items the game leaves in empty rooms (found with the playtest tool)

- **Failing scenario:** `animal_products` (manual until fixed). A grown, fed
  chicken lays overnight; the game puts the egg in the coop's
  `grid.lost_items` (`Stable.gml:463`), a list of items waiting for somebody
  to enter the room. That list exists only in the host's game: the snapshot
  does not carry it, and the mod's item sharing only sees real `obj_item`
  instances. A farmhand alone in the coop finds nothing; the host picks the
  egg up when walking in. Seen on screen 2026-12-09 (no duplicates).
- Same path, same gap: pet gifts (`obj_pet.gml:62`), animals' drops
  (`obj_player_animal.gml:137`, `AnimalFsm.gml:271`), quest rewards
  (`QuestUtils.gml:183`), objects broken or harvested with nobody in the room
  (`Grid.gml:880`, `GridUtils.gml:313`), scene items (`Mist.gml:734`).
- **Fix idea:** the host turns its grids' `lost_items` into tracked items
  (a `gid` each, in its live list, removed from `lost_items`) when they are
  made, or at the latest when anyone enters that room; a farmhand entering
  asks the host's live list as it does after a scene (`mt_items_restore`).
  Then `animal_products` must pass and `items_no_duplicate` stay green.

## 2. Decisions for the maintainer

- **Where a farmhand lives.** Today every farmhand shares the host's house
  (one house, the host's upgrades). Stardew gives each farmhand a cabin. A
  marriage would move the spouse into the host's house.
- **Town rank.** Renown is personal: a farmhand starts at rank 0, so Crown
  requests (rank 40) and rank rewards start from zero for them. Keep it, or
  share it like the museum.
- **X50 option (b):** keep story mode on in the farmhand save and skip only the
  world-changing scenes. Would also fix section 1 at the root, but is larger.

## 3. Tests to add (untested in `docs/MECHANICS.md`)

Done 2026-12-09: a season change (`season_change`), a festival morning
(`festival_morning`), the Shooting Star night (`night_festival_scene`), shop
stock (`shop_stock_same`). Still to add, in the order a normal week reaches
them:

1. A farmhand collects from a machine (animal products: see 1b;
   `animal_ready` makes an animal lay overnight).
2. A farmhand walks into the mines through the door (the door is a world
   object removed by the host's story scene).
3. The festival events themselves: Spring and Harvest rankings, the Animal
   Festival entry with the host's animals (can both enter the same one?).
4. The fish trap haul (`fish_trap_rarity` is world data the mod does not send).
5. Mine treasure and ritual rooms with two players on a shared floor.
6. Breeding with treats given by a farmhand.
7. Before anyone gets that far: a farmhand's wedding and children; a new year.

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
