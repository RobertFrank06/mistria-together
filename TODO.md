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

## 1c. Fish trap: one trap, two hauls

- **Failing scenario:** `fish_trap_once` (manual until fixed). The beach fish
  trap's state is two globals (`FISH_TRAP_TIMESTAMP`, `FISH_TRAP_RARITY`,
  saved in `gamedata`); the snapshot does not carry them. The host baits the
  trap; the farmhand's trap is still empty, so each player baits and opens
  their own: two hauls a day from one trap.
- **Fix idea:** the trap is world state: put both globals in the snapshot,
  and send a change when either player baits or opens it (a small message,
  host decides who opened first). Decide first whether one shared trap is
  wanted (DESIGN.md section 3).

## 1d. Farm expansion entry is open for a farmhand

- **Failing scenario:** `farm_expansion` (manual until fixed). Each game puts
  collision on the expansion's entry cells while loading the farm
  (`Game.gml:339`, `setup_expansion_blockers`), only if `FARM_EXPANDED` is
  `false`. A farmhand's game loads before the snapshot sets it, so the
  check sees `undefined` and never blocks: seen with the playtest tool, the
  host stops at the entry, the farmhand walks into the unbought field. After
  the host buys it, the farmhand's farm is expanded the next morning (OK).
- **Fix idea:** after applying the snapshot, a farmhand with
  `farm_expanded == false` calls `setup_expansion_blockers(GRIDS[LocationId.Farm])`;
  when the host buys it the same day, send it (`expand_farm()` on arrival)
  instead of waiting for the morning.

## 1e. A treasure room and the real floor share changes

- **Failing scenario:** `mine_treasure_room` (manual until fixed). The
  Treasure Hunter and Lost to History perks swap one floor of that player's
  run for a treasure or ritual room (`DungeonRunner.side_levels`), under the
  same floor number. Shared mines name a floor by its number only
  (`mt_sync_grid_ref`, `g[2]`), so the farmhand erasing an object in their
  treasure room erased the object rooted at the same cell on the host's
  real floor 3 (seen 2026-12-09). Puts and breaks travel both ways.
- **Fix idea:** add the room to the dungeon grid ref (side room or not, or
  the `gm_room`), and ignore changes from a different room; the mines
  removal list (`mt_mines_note_removed`) must key on it too.

## 1f. A farmhand's breeding treats are lost

- **Failing scenario:** `breeding_farmhand` (manual until fixed). Giving the
  treats sets `ate_breeding_treat` and `breeding_with` on both animals
  (`obj_player_animal.gml:231`); the host's new day pairs them
  (`Stable.gml gather_breeding_pairs`). The `an` message does not carry
  those fields, so a farmhand's treats stay in their own game and the next
  morning's snapshot drops them. The same steps by the host start the egg
  on both (checked 2026-12-09).
- **Fix idea:** send `ate_breeding_treat` and `breeding_with` in `an` (or a
  small message), applied by the host; mind the treat item, already spent
  in the farmhand's inventory.

## 1g. Morning scenes under the "Waiting for the host's morning" popup

- **Failing scenario:** `morning_scene_popup` (manual until fixed): the
  popup covers the farmhand's wedding every second it was checked. Found
  first with the playtest tool. Scenes that start on waking
  (`wake_up_sequence`: the wedding, births, `manually_triggered_in_morning`)
  run in a farmhand's game at once, while `mt_night_wait_morning` opens its
  popup and waits for the snapshot. The snapshot is not applied during a
  scene (`mt_sync_try_apply_pending`), so the popup stays over the scene and
  reopens twice after OK. The player gets through by pressing OK three times;
  then the wedding, the photo and the night are fine.
- **Fix idea:** no popup while a scene runs (`MIST.is_running()`), or hold
  the morning scene until the snapshot is in.

## 1h. A proposal takes everyone's engagement rings

- **Failing scenario:** `proposal_ring` (manual until fixed). Proposing runs
  `process_proposal` -> `remove_item_from_world(ItemId.EngagementRing)`
  (`Ari.gml:1269`): it drains every ring from all item slots (chests
  included) and floors. On a shared farm the farmhand's proposal took the
  host's ring out of a shared chest (seen 2026-12-10), and the chest sync
  sent the empty chest to the host. The host's proposal would take the
  farmhand's spare rings the same way.
- **Fix idea:** while online, limit the removal to the proposer's own
  inventory: wrap `remove_item_from_world` for the engagement ring (or
  restore the shared chests' rings right after `process_proposal`, before
  the chest scan sends them).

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

Done 2026-12-09: season change and new year (`season_change`,
`new_year`), festival mornings and announcements (`festival_morning`,
`festival_quests`), the Shooting Star night (`night_festival_scene`), shop
stock (`shop_stock_same`), apiaries (`apiary_shared`), the mines door
(`mines_door_shared`), the Animal Festival entry (`animal_festival_entry`),
town/forage/dig spots after nights (`town_after_night`), Friday night at the
Inn (`friday_inn`), dates (`date_farmhand`), legendary fish
(`legendary_fish_personal`), secret caves (`secret_caves_shared`), mist
sight (`mist_sight_personal`), festival rankings (`festival_ranking`), the Animal Festival judging
(`animal_festival_scene`), a proposal (`proposal_ring`, gap 1h), a farmhand's wedding and child
(`child_farmhand`); with the
playtest tool: a farmhand's wedding.
Gaps found: 1b to 1g. Still to add:

Nothing left from `docs/MECHANICS.md`; add a row and a scenario for any
new system found.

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
