# Review: what a farmhand can and cannot do (story, quests, shared world)

Found by reading (no game run). Game paths are under `assets/gml/`.

## S1. Two town quests share one turn-in box cell (confidence: high for the clash, medium for how it fails)

- Game: `fiddle/quests/story_quests.toml`: `replenishing_mistrias_food_reserves_2` stage 1 and
  `repair_the_inn` stage 1 both use `supplied_items.point = "town/gucci_chest_location"`.
  `scripts/GameplaySystems/Quests/QuestLog.gml:240-250`: starting a stage `write_node`s a TurnInBox; if
  the cell is taken it does `assert_eq(box.quest_id, this quest)`. In solo play the two quests are
  never open together (letters chain: food 2 -> barn -> inn, `letters.toml:806-930`).
- Mod: `mod/mt/gml/MtItems.gml:378-406` (`mt_items_foreign_quest_box`, `mt_items_quest_boxes`): a
  TurnInBox of any quest counts as "the box is there" (line 401), and one of another quest is
  refused on interact (line 411).
- Steps: each player has these quests alone, so players at different points of the chain are
  normal (a farmhand who joins late always is). A: the host is at `repair_the_inn` stage 1, its box
  stands; the farmhand's `replenishing_..._2` reaches stage 1 (end of the pt_1 scene).
  B: a farmhand leaves its food-2 box standing and stops playing; later the host reaches the inn.
- Effect: the game's assert fails as the stage starts (an error or crash if assertions are live in the
  release build; not verified). If it passes silently, the later player gets "This box belongs to a
  quest you do not have" and Adeline checks the wrong box, until the other player hands in. In B
  nobody ever does, so the host can never repair the inn (also playing alone: the guard at line 411
  runs outside a session too), which blocks the whole farm (inn world mod, stone refinery letter).
- Refuted? `quest_box_shared` uses one quest (`repair_the_bridge`) for both players, so ids always
  match. TODO.md "Town repairs together" covers one quest handed in by another player, not two quests
  on one cell.
- Minimal fix: make `quest_id` a local label: each tick (and before a stage can start, i.e. for any
  active quest with a current or next stage using a Chest point) set the standing box's `quest_id`
  to the local player's quest for that cell (never synced back as a difference); keep the items.
- Scenario sketch: extend `quest_box_shared`: host `quest_start repair_the_inn stage 1`; guest
  `quest_start replenishing_mistrias_food_reserves_2 stage 1`; expect no error in the guest, its box
  opens its own menu, and after the guest is gone the host can still open the inn box. Then the
  reverse order.

## S2. Festival gathering takes the others' flowers and berries out of shared chests (confidence: high)

- Game: `scripts/GameplaySystems/Quests/QuestLog.gml:160-163` (the `gather` turn-in of
  `the_spring_festival` and `the_harvest_festival`) scores `total_item_count(item)` and then runs
  `remove_item_from_world(item)`. Both (`scripts/GameplaySystems/Player/Ari.gml:1163-1172,
  1269-1343`) cover every chest in the world (`STORAGE_NODES`), dropped items and lost items, not only
  the bag. It runs on the festival morning when that player's `..._festival_morning` scene ends
  (Spring 17 / Fall 10, triggered on the farm), or at day end (`Festivals.gml:308-311`).
- Mod: nothing guards it. Only engagement rings are put back (`MtProgress.gml:620-668`); the chest
  scan sends the emptied chests to everyone like any edit.
- Steps: host keeps 40 Breath of Spring in a chest; farmhand has 0 (both have the quest). Festival
  morning, the farmhand leaves the house first.
- Effect: the farmhand is ranked on the host's 40 flowers and gets the tier rewards; the host's
  chest is emptied, and the host then scores only what is in its bag. If both scenes run within the
  chest sync delay, the same flowers are rewarded twice. Dropped flowers of others go too.
- Refuted? `festival_ranking` sets `quest_artifacts` directly (`festival_score`), so no gathering is
  exercised; DESIGN section 3 says quests are personal, chests shared; no README/MECHANICS/TODO line.
  Solo counting of chests is vanilla; the cross-player part is new.
- Minimal fix: generalise the ring guard: while the gather stage is active, record the count of the
  item in each shared storage node (and do not let the removal reach other players): when the stage
  advances, put the chest contents back. Whether chest flowers count for every player or only the bag
  counts is a DESIGN decision; either way one player's turn-in must not empty the chest before the
  others scored.
- Scenario sketch: host puts `breath_of_spring` x40 in a farm chest; both `quest_start
  the_spring_festival`; farmhand runs `quest_progress` (same code path); expect the host's chest
  still holds 40 and the host's score is 40.
- Same mechanism, smaller: `objects/system/parents/par_NPC.gml:1244` `remove_item_from_world(
  MysticalFeather)` after a married player's family talk also deletes a feather another player keeps
  in a shared chest.

## S3. A farmhand who is away for the wedding morning is engaged forever (confidence: high)

- Game: `scripts/GameplaySystems/Player/AriUtils.gml:85`: the wedding starts only in
  `wake_up_sequence` when `CALENDAR.time == ARI.wedding_date` (exact). `wake_up_sequence` runs after
  the night summary (`EodMenu.gml:962`), on loading an autosave (`Taxi.gml:151`) and after a sleep
  taxi (`Taxi.gml:281`). Solo, the day cannot pass without the player. Proposing needs
  `ARI.fiance() == undefined` (`par_NPC.gml`, the ring interaction).
- Mod: `MtSync.gml:697-729` (`mt_sync_catch_up_morning`) does not look at the wedding, and the
  farmhand's game runs no `wake_up_sequence` when the snapshot moves it to a later day.
- Steps: farmhand proposes and picks day W; it is not connected for the night into W (quits the day
  before, the host sleeps alone or with others), then joins on W or later. It loads its old day
  (no wedding), the snapshot moves it to W or past it.
- Effect: the wedding never happens. It stays engaged, can propose to nobody, and the townsperson
  stays locked for the other players (`ms`). The anniversary facts (`T2r.gml:113-122`) still treat
  the date as a wedding.
- Refuted? `child_farmhand` marries while present; MECHANICS "Rejoining after the host played days
  alone" lists letters, birthdays, festival quests, not the wedding; pending births use `<=` and are
  fine at the next morning.
- Minimal fix: in the catch-up (and first snapshot), if `ARI.fiance() != undefined` and
  `ARI.wedding_date <= CALENDAR.time` and no spouse, move `wedding_date` to the next day passing
  `date_eligible_for_wedding` after today.
- Scenario sketch: as `festival_rejoin_late`: farmhand engaged with `wedding_date` = day+1, leaves;
  host sleeps two nights; farmhand rejoins; expect `wedding_date > today` (and after the next night
  the wedding scene plays).

## S4. World mods whose requirement is an `or` / `invert` never reach a farmhand (confidence: high for the code path, low impact)

- Game: `fiddle/requirements.toml`: `priestess_crystal_removed` is an `or`, `broke_bell` is
  `seen_cutscene` + `invert`. `scripts/StoryExecutor.gml` `fulfill_requirement` has no case for
  `Or`/`Invert`; it throws (`impossible`, `Debug/Incomplete.gml:39`).
- Mod: `MtProgress.gml:552-573` catches the throw and warns, so the mod stays disabled (retried on
  every `wu`).
- Steps: the host finishes `dragon_tablet_pt_4` (or is between bell tower pt_1 and pt_2); a farmhand
  visits Seridia's chamber (or the bell tower).
- Effect: the farmhand still has the priestess crystal (its collision edit differs from the host's)
  while the barrier and house from the same scene are applied; the bell is not shown broken.
  `MECHANICS.md` lists these world mods as shared; `progress_unlock` only uses plain ones.
- Minimal fix: in `mt_progress_fulfill_mod`, for `priestess_crystal_removed` mark
  `dragon_tablet_pt_4` seen (the `closed_final_seal` mod already does); for `broke_bell` mark only
  `repair_the_bell_tower_pt_1`.
- Scenario sketch: host `scene_history` + `repair_the_bell_tower_pt_1`; after the join the farmhand's
  `world_mod_enabled(BellTowerBellBroken)` is true.

## Checked and found sound

- Quest scenes a world unlock marks as seen still play: quest cutscene queries call
  `MIST.request_scene` without the history check (`obj_ari.gml:1233-1290`), and turn-in
  conversations request theirs the same way. No farmhand quest stalls on the marks from `wu`.
- All 34 world mods' plain `seen_cutscene` requirements, Saturday market included, follow the host;
  the two heart-gated areas are taken back out.
- Farmhand story quests that start from letters or unflagged scenes (bridge, mill, inn, etc.) can be
  started and completed; needing the materials and gold again after the host did it is the known
  "Town repairs together" item. Seal and tablet quests are story-mode only (X50).
- Turn-in box of one quest handed in by another player is put back; a player without the quest gets a
  notice, not a half-built menu. Residual: under 1 s between the erase arriving and the put-back a
  requirement check would hit the game's assert (`Requirements.gml:449`); not listed as a finding.
- Request board, crown requests and shipped-item counts: personal, shared bin documented. Fetch,
  Tali and Stillwell quests use the player's own bag and kills (with shared mines only the killer
  counts).
- House size and upper floor are copied from the host, so requirements on them agree.
- Proposal ring removal is guarded for shared chests; romance choice locked for a taken townsperson.
- Shooting Star brooch removal at festival end only removes a festival-only item.
- Heart events read the player's own history and relationships; scene edits to the shared world in
  unflagged scenes are limited (March 8 rock, Hayden barn chop, children weather) and are sent or
  overwritten like any edit.
- Not checked: nothing here was run in a game; T2 conversation files were not read line by line;
  pet-related content (farmhands have no pet by decision).
