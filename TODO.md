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
`fiddle/requirements.toml`). The mod shares world mods but not those scenes.

- **Saturday Market.** `saturday_market_unlocked` = seen
  `repair_the_bridge_pt_2`; `SATURDAY_MARKET.on_new_day` checks it in the
  farmhand's own game, and the snapshot does not carry
  `saturday_market_vendors`. Expected: a farmhand finds no stalls on
  Saturdays. **Scenario first** (`market_farmhand`: host with the scene in its
  history, farmhand joins, a Saturday, compare `SATURDAY_MARKET.stalls`).
- **Dragon shrine, essence, refining, water tablet** (`repaired_dragon_shrine`,
  `collect_essence`, `unlocked_refining`, `use_water_tablet`): the same cause.
- **Fix idea:** the host sends the scene ids that only open things (a list kept
  in the mod, not the whole history), and the farmhand adds them to
  `MIST.scene_history` without playing them, the way `progress_unlock` shares
  world mods. Write the rule into `DESIGN.md` section 3 first. Check that no
  added scene starts a story quest or a letter on the farmhand.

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

In the order a normal week of play reaches them:

1. A farmhand collects from a machine and an animal product (eggs, milk).
2. A season change with two players (crops wither, the calendar, the
   snapshot of day 1).
3. A festival day with two players: both can attend, the day ends together.
4. A farmhand walks into the mines through the door (the door is a world
   object removed by the host's story scene).
5. The fish trap haul (`fish_trap_rarity` is world data the mod does not send).
6. Mine treasure and ritual rooms with two players on a shared floor.
7. Breeding with treats given by a farmhand.
8. Before anyone gets that far: a farmhand's wedding and children.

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
