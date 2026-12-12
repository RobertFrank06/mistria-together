# To do

The open work, in order. Finished work is in git history (the reviews N, R,
V, X and Y: `git show 2628117:HANDOFF.md`).

## How to work from this file

- One item is one commit (or a few); the commit message names it.
- Scenario first: write the test, see it fail for the expected reason, then
  fix, then run the affected tag (`tools/gametest.py run --tag <area>`). Run
  the full suite before a release.
- Rules go in `DESIGN.md`, game facts and the message table in `AGENTS.md`,
  the state of each game system in `docs/MECHANICS.md`, open work here.
- When an item is done, delete it here and update its row in
  `docs/MECHANICS.md`. No status log: results go in the commit message.

## 1. Next

- **Town rank: a joining farmhand does not raise the farm** (maintainer,
  2026-12-11; `DESIGN.md` section 3). Remove the `rg` field `top` and the
  host's raise to it; a farmhand below the farm is still raised. Turn
  `town_rank_join` around first: a farmhand with a higher rank joins, the
  host's rank stays, the farmhand keeps its own. Wire change: bump
  `MT_PROTO`. Wait for the maintainer to start it.
- **Rig fix waiting for the maintainer** (uncommitted, 2026-12-11):
  `textbox_next` in `MtDev.gml` now advances dialogue only as a real click
  can (typing finished, once per line, not between states). With it
  `animal_festival_scene` passes (2 of 2) and can leave manual mode; the
  other dialogue scenarios pass too. The full suite passed with it and
  `animal_festival_scene` out of manual mode (174/174, 2026-12-11). Keep or
  drop it.
- **Found by testing (2026-12-11): what has to be done.** Each named
  scenario fails today: fix until it passes, then run the full suite. The
  items marked "from the code" have none; write one first.
  - *Festival quest for a farmhand who joins late or comes back*
    (`festival_join_late`, `festival_rejoin_late`): on Spring 17 the host has
    `the_spring_festival`, the farmhand does not (new or returning). When a
    farmhand's game takes a later date from the snapshot, start the quests
    the skipped mornings would have started: the festival's
    `associated_quest` when today is a festival day (`Festival.new_day`), and
    the announcement scene's quest when the date is past it. Recommendation
    11 in section 3 covers the wider case (mail, date quests, daily flags):
    decide how far to go.
  - *Once-a-day objects after a rejoin* (`rejoin_daily_flags`): a farmhand
    who used their espresso machine, left, and came back after the host slept
    into the next day still cannot use it ("used today"). `used_object_today`
    is saved with the player and cleared only in `ARI.on_new_day`
    (`Ari.gml:24`), which a farmhand's game does not run for nights it
    missed. The same holds for the spouse gift furniture (restoration objects)
    and the other per-day flags `on_new_day` resets (gossip, arena floor
    seen). When the snapshot moves a farmhand's game to a later day, clear
    those flags as `on_new_day` would (or run the per-player half of the
    morning once); this is the "daily flags" part of recommendation 11.
  - *Letters after a rejoin come a day late* (`rejoin_mail`, 2026-12-12): a
    farmhand who left on spring 1 and came back on the host's spring 2 has no
    museum letter (due spring 2) that day; it comes the next morning. The
    mailbox is filled in `Inbox.on_new_day` (`NewDay.gml:192`), which adds
    every letter whose requirements now pass, so most letters (and the
    quests they start) only come one morning late. Letters tied to one day
    are lost: the 36 birthday letters (`is_player_birthday`) if the
    farmhand's birthday fell in the skipped days, and the 2 `is_day_type`
    ones. When the snapshot moves a farmhand's game to a later day, run
    `ARI.inbox.on_new_day()` once (birthday letters for skipped days need
    the date checked per skipped day); the "mail" part of recommendation 11.
  - *Tesserae Tree shaken by both players at once* (`tesserae_shared`): 20
    coins instead of 10; one shake alone is shared correctly. The coins are
    dropped by each game. Let only the host's acceptance count: a guest's
    shake asks the host (as `bq` does for buildings), or the coins of the
    second shake are dropped as one claimable set. Low priority: both must
    press within the sync delay.
  - *Enemy floor reward chest differs between games* (`mine_enemy_floor`,
    fails about half the time): on a shared enemy floor each game writes the
    locked reward chest by the ladder itself when the floor starts, with
    `choose(TreasureChestGold, TreasureChestSilver)` (`DungeonRunner.gml:175`,
    unseeded), so the host can have a gold chest and the farmhand a silver
    one at the same root (seen: host gold, farmhand silver at 74,32 on floor
    86). The rest works: each game runs its own fight, the host's win does
    not end the farmhand's, and each finishes its own fight.
    Make the tier the host's: seed the random state before that write from
    the host's mine seed and floor (as the room build is), or replace a
    guest's chest with the host's kind when the floor's objects arrive. Then
    check what opening the chest does for the other player (one shared chest,
    or one each) and decide which is wanted.
  - *Date photos hung by a farmhand* (from the scripts, no scenario; rows
    "Date photos" in `docs/MECHANICS.md`): a placed photo keeps only an index
    into its owner's `DATE_PHOTOS`, so another player viewing it sees their
    own photo at that index, or a placeholder; never a crash. The house is
    shared, so a photo a farmhand hangs at home is seen by everyone. Low priority:
    either send the photo itself with the object, or show the frame only to
    players who are not its owner.
  - *A carried animal is not drawn for the others* (from the code, no
    scenario): `mt_players_local_state` (`MtPlayers.gml:87`) sends no held
    sprite while `held_animal_render_callback` is set, so the other players
    see empty hands. Cosmetic, lowest priority: send the animal's kind and
    variant in `ps` and draw it with the game's own held-animal callback.
  - *Secret area chests are taken by the first player only*
    (`secret_chest_personal`): the game gives each player the Narrows chest's
    loot once (its count `SECRET_NARROWS` is saved with the player), but the
    mod sends an opened chest to the others as it does on a mine floor (one
    chest, one opener). When the farmhand opens it, the host's chest closes
    too; the host can open it again only after leaving the room and coming
    back, and then gets nothing. The other way round, the farmhand got one
    essence stone and no statue. So only one player can ever get the Ocarina
    Sprite Statue and its crafting scroll (the beach chest's Water Sprite
    Statue and the tower's song crystal are the same object,
    `TreasureChestSecret`). Leave `TreasureChestSecret` out of the
    opened-chest sync so each game opens its own, then check the scenario
    passes and that mine chests are still shared (`mine_chest_shared`).
  - *A spell's look is not drawn for the others* (looked at with the
    playtest tools, no scenario): during Fire Breath the caster glows and
    breathes fire in their own game, and the others see them standing idle;
    the fire's effect on objects is shared (`fire_breath_shared`). The pose
    carries only the base animation, and the breath is drawn by the caster's
    own spell state (`AriFsm.gml`, `emit_fire`). Cosmetic: send the active
    spell in `ps` and draw its glow and fire on the other players' copy.
  - *A cast fishing line is not drawn for the others* (looked at with the
    playtest tools, 2026-12-12): the caster sees the line and the bobber in
    the water, the others see them holding the rod up and nothing in the
    water. The line and bobber are the caster's own fishing objects
    (`FishFsm.gml`), which are never sent. Cosmetic: send the bobber's cell
    while fishing and draw a line and bobber for the other players' copy.
- **Flaky: `animal_festival_entry`** failed once (2026-12-10) waiting for the
  host to be free: the host was paused with no menu or scene open. Find what
  paused it if it comes back.

## 2. Release 1.6.2

On `main`, not tagged (`MT_PROTO` 16; contents in `AGENTS.md`, version
plan). **Not tagged until every mechanic is checked to work** (maintainer,
2026-12-11): every `docs/MECHANICS.md` row OK or a gap the maintainer
accepts, the manual scenarios included, and section 1 done. Then the release
checklist in `AGENTS.md`, and the maintainer's go-ahead.

Rows `docs/MECHANICS.md` marks untested: none (2026-12-12). Every row has a
scenario, a playtest look, or a reason from the code (marked "from the
code" in section 1: carrying an animal, date photos, fish spots). Other
mods are played by `mod_item_unknown` without a second mod. Jumps,
tool swings, swimming and being hurt were looked at and are fine; spells
and the fishing line are gaps in section 1.

Last full suite: 179/185 on `52779a7` (75 min, 2026-12-12). The six
failures are the gaps in section 1: `festival_join_late`,
`festival_rejoin_late`, `tesserae_shared`, `mine_enemy_floor` (reward chest),
`rejoin_daily_flags`, `secret_chest_personal`. Two scenarios failed once
on the test's own timing, now fixed in the scenarios: `parked_items_overnight`
counted eggs still flying to the farmhand (2 of 14 runs), and
`mine_enemy_floor` missed a fight end when the closing scene had already
started. Added after the run, each failing as expected: `night_perk_farmhand`
(decision 10), `rejoin_mail` (section 1), `fire_fruit_tree_setting` and
`mod_item_unknown` (section 3). Manual `child_farmhand`
passes (509 s). The quick tier takes about 2.5 min. Most of the remaining
time is real nights (about 18 s each in 46 scenarios) and scenes.

## 3. Decisions for the maintainer

Recommendations (assistant's, 2026-12-11; the maintainer decides), by how
much they matter for playing together:
1. Game versions: **refuse** a join on another game version. Cheap, and all
   three reference games do it; a mismatch can break shared objects.
2. Marrying the same townsperson: **refuse** a taken townsperson (host keeps
   the record). Stardew's rule; two spouses in one house reads as a bug.
3. Fire on fruit trees: **use the host's setting** on shared grids. The
   world's owner decides what can destroy it.
4. Date photos: wrong picture only, no crash (from the scripts): **accept
   for now**, note in the README.
5. Night perks: **count a perk if any player has it**. A farmhand who picks
   ranching perks otherwise gets nothing.
6. Text chat: **yes, small** (F9 panel line, last few messages). All three
   reference games have one.
7. Other mods: **warn only** (list differs), no refusal: MOMI mods are often
   cosmetic.
8. Shipping bin: **keep the even split** for now; per-player pay needs a
   record of who put what in, for little gain among friends.
9. Map markers and host kick: **later**; name tags and the password cover
   friends' sessions.
10. X50 option (b): **later**; the current scene list works.
11. Joining on a later day than the farmhand's save (skipped mornings,
   festival quest): **run the per-player morning steps once on join** when
   the farmhand's date is behind (`ARI.on_new_day`, the festival's
   `new_day`, the inbox), without the grid part. Test first.


- **X50 option (b):** keep story mode on in the farmhand save and skip only
  the world-changing scenes. Would replace the unlock-only scene list
  (`mt_progress_unlock_scenes`) at the root, but is larger.

- **Two players marrying the same townsperson** (`docs/MECHANICS.md`
  decision 4). Stardew allows one player per villager. Here nothing stops a
  second proposal, since each game has its own townsfolk. Proposed: the host
  keeps who is married to whom (a world fact) and refuses a proposal to
  someone taken. Turn `marry_same_townsperson` around first.
- **Text chat** (decision 6). Stardew, Terraria and Minecraft all have one.
  Add one to the F9 panel or behind a key?

- **Players on the map and a host kick** (`docs/MECHANICS.md`, co-op
  features). Stardew and Terraria show other players; the mod shows name
  tags only in the world. Stardew's host can `/kick`; here only a password
  keeps someone out. Add either?
- **Fire burning fruit trees follows the acting player's setting**
  (`can_burn_fruit_trees`, `docs/MECHANICS.md` "The game's own settings").
  A farmhand with it on can burn the host's fruit trees. Use the host's
  setting on shared grids? Tested by `fire_fruit_tree_setting` (2026-12-12):
  with the host's setting off and the farmhand's on, the farmhand's fire
  burns an apple tree and it is gone on the host's farm too (with both off
  it stays). It checks the proposed rule and fails today.
- **Night perks only count for the host** (`docs/MECHANICS.md` decision
  10). Ranching perks (Barnyard Bounty, Eggstra, Gemini Season, Close Bond,
  ...) and Deliberate Debris are read in the host's new day, so a
  farmhand's do nothing for the shared animals. Count a perk if any player
  of the farm has it? Tested by `night_perk_farmhand` (2026-12-12): with
  the farmhand's Close Bond a petted, fed chicken gains nothing overnight,
  with the host's it gains 2. It checks the proposed rule and fails today.
- **Players on different game versions** (`docs/MECHANICS.md`, Different versions): only the mod's version is compared, not Fields of Mistria's own. Refuse a join when the game versions differ, as Stardew, Terraria and Minecraft do?
- **Players with different other mods**: warn when the MOMI mod lists differ (tModLoader syncs them and refuses mismatched versions; Stardew needs a community mod for this)? Tested by
  `mod_item_unknown` (2026-12-12, an unknown item id sent in the shipping
  bin, as a game with an item mod would): nothing crashes and both stay
  online, but the host loads it as `unknown_item`, and when the host then
  changes the bin the farmhand's own item is replaced by `unknown_item`:
  the player with the mod loses it. Besides warning, a receiver could keep
  a container it cannot read fully as it was sent (not load it, or keep the
  unknown entries' original ids and send those back).
- **Date photos placed by a farmhand** (`docs/MECHANICS.md`, Date photos): others see the wrong photo or a placeholder (checked in the scripts: no crash). Accept as cosmetic, or keep placed photos off shared grids?
- **Shipping bin with separate wallets** (`docs/MECHANICS.md` decision 9).
  Today the bin's total is split evenly between the players online; Stardew
  pays each player for what they put in. Keep the even split, or pay per
  player (needs a record of who put each item in)?

## 4. Known limits (README), not planned

`docs/MECHANICS.md` keeps these as Gap rows, each with a scenario showing
today's behaviour. Change one only when the maintainer asks.

- **Monsters and their drops** are each player's own in the mines
  (`monsters_personal`).
- **The pet** is the host's; farmhands have none, others' pets are not drawn
  (`pet_host_only`).
- **Mounts** are personal and not drawn for the other players
  (`mount_not_shared`).

## 5. Small, open on purpose

- **X5 (perf).** The file bridge polls every 3 ms and the game writes about 20
  batch files a second. Fine on Linux; needs a CPU reading on a Windows
  machine before changing anything.
- **X24 (perf).** The host's restore of loose items after a room entry with
  200 items (0.5 s before X2) was never measured again. Measure with the dev
  overlay; fix with a `gid -> instance` map if still slow.
- **X25 (perf baseline).** Sync costs on a new farm: 0.35-0.5 ms a frame, the
  signature scan 1.3-1.5 ms every 40th frame, 13 ms on entering the farm, the
  host stalls 0.55 s per snapshot. A note to compare against, not a bug.
- **X13 (security note).** The hub moves a player's UDP traffic to any address
  that sends a datagram with that player's token. Kept as a note: everyone in
  a session is trusted (README).

## Playtesting

`tools/playtest.py` and its MCP server (`docs/PLAYTEST.md`): look at what a
farmhand sees before writing a scenario for it. New game systems found get a
row in `docs/MECHANICS.md` and a scenario.
