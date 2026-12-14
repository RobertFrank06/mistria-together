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
  - *Date photos hung by a farmhand* (2026-12-13): the object message `wo`
    now carries the picture (`dp`); the receiver finds or adds it in its own
    `DATE_PHOTOS` and points the object at that entry (`date_photo_shared`,
    which points an apiary at a made-up photo because a real one only goes on
    a wall). A photo hung before a player joins is sent again with its picture once
    their snapshot is applied (`date_photo_join`). Picking a hung photo up is right (the import already pointed it at the
    picker's own list). A photo *item* on the ground or in a chest carries its picture too
    (`dpp`; `date_photo_item` for the drop, `date_photo_chest` for a chest).
  - *A spell's look is not drawn for the others* (2026-12-13, Fire Breath):
    the pose carries `fg` while the caster's `fire_breath_time` runs and the
    other game sets the copy's `par.blend` as `emit_fire` does
    (`fire_glow_seen`: the host's copy of the farmhand has the glow while it
    lasts and loses it after). The first try failed because `current_time`
    is not a number in this runtime (the warning showed it). Looked at: the
    copy glows orange. The flame puffs are drawn on the copy as pictures only (the real
    `obj_fire_breath` has damage and is never made there; looked at: a
    trail of puffs in the facing direction). Other spells' looks are not sent.
  - *The cast fishing line* (2026-12-13): the bobber is drawn for the
    others (pose fields `bx` `by` `bs` `bi`) and a thin thread from the
    caster to the bobber is drawn on the ghost. Seen with a real cast in the
    rig (the working input is a mouse click on the water with the rod
    selected, not the tool keys: `playtest.py mouse p2 480 400 --screen
    --click left`): the host's copy of the farmhand shows the thread down to
    the bobber, like the farmhand's own screen. Its first version threw
    (`draw_set_alpha` does not exist here) and took the bobber down with it;
    the thread now uses a stretched `spr_pixel` in its own guard. The host's copy first showed
    the rod pointing up and back (the copy looped the cast animation, the
    caster's holds its last frame); the copy now holds the last frame of
    `FishCast` too and the rod points at the water (looked at). No scenario (a cast needs water, the fishing tutorial closed
    and a mouse click); the bobber's own object is never created on a copy.
- **Flaky: `mine_enemy_floor`** (fixed 2026-12-14, test side). Three causes, all in the scenario: a picked-up
  drop's popup paused the farmhand's game (it now closes them), the check ran before the fight's
  opening scene had started (`to_fight` waits until each game is fighting), and, the one behind
  most failures, **the farmhand was killed**: the game log showed `Running mist scene: dying...` and
  the clinic. The dev `arena` heal only healed on a poll and nine monsters beat a standing player
  between polls; it now also sets the game's own `god_mode`, and the pauses poll. The monster-kill
  sharing was never involved (`mk` sent/received 0/0 in every failing run; the scenario prints
  them). 16 of 16 solo runs passed afterwards, and the `mines` tag 11/11.
- **Flaky: `mines_door_shared`** failed once in the full run of 2026-12-13 at "the farmhand's door is
  gone the next morning" (the door was gone for the host and still there for the farmhand after the
  night) and passed 5 of 5 solo runs and on the retry. Artifacts: `failures/mines_door_shared/` of that run.
  Look at the farmhand's `wd` for the door across the night if it comes back.
- **Flaky: `tesserae_shared`** (explained 2026-12-14): the game pulls a loose coin to a player within
  about 50 px, and the coins scatter about 40 px, so a player standing near the tree collects one
  coin: both games then count 9 on the ground. That is the game, not a loss. The scenario now accepts
  9 or 10 if both games agree. The host's `items scan failed: "expired instance"` seen with it was a
  real bug in `mt_items_scan_pickups` (the host's own claim can be answered at once, destroying
  the item, and the next line wrote `kill_timer` on it): fixed with an `instance_exists` check. Moving
  the tree farther away does not work: the farmhand then no longer sees the tree become ready in
  time, since changes far from a player are found by the periodic scan.
- **Three-player scenarios fail now and then on this 8 GB machine** (2026-12-14, from the logs of five full runs and a
  run of the seven three-player scenarios): `animal_move_three_players` failed once in each full run, first a `tp` or
  `title_join` timing out after 20 s (a game at 0.02 fps under load), once "p1 exited while waiting for online"; the
  retry always passed. `night_drop_three_players` and `peer_guards` failed in the solo group run with "p3 / p2 exited
  while waiting" within 15 s: a game process dying when the third game starts, with no mod error in the logs. The
  kernel log confirms the cause: `Out of memory: Killed process (FieldsOfMistria)` (`journalctl -k`, 2026-12-14
  03:49; the machine has 7.7 GB and the third game lives in swap). Not a mod fault. `tp` and `title_join` now wait 45 s instead of
  20 s in the shared helpers; the exits need more memory (or `--retries 1`, which the full run uses).
- **`monsters_shared` found a real bug in the monster-kill sharing** (fixed 2026-12-14). It failed about 1 run in 10, in both
  directions. With the state printed on failure: the two games had numbered the same two monsters in different orders (host
  kinds `[4, 10]`, farmhand `[10, 4]`), because the numbering followed the instance id, which depends on the order the game made
  the monsters in. A kill number then meant another monster (or none) in the other game. The numbering is now by kind, then
  position (both come from the shared seed), and the scenario asserts the two games agree. The dev kill also counts the kill as
  the game's destroy handler does (a monster destroyed mid-AI can stop that short). 48 of 48 runs passed afterwards. The earlier
  causes in the test stay fixed: the first-visit tutorial popup (it `settle`s both games), a floor with one monster (it takes
  the first of floors 1 to 6 with two or more), and monsters beating a standing player (both are invulnerable).
- **Flaky: `factory_collect_farmhand`** failed twice in a row in the full run of 2026-12-14 at "one reward, seen by both":
  the host saw the honey, and three seconds later both games had none (a player near the apiary was pulled the
  reward by the game, as in `tesserae_shared`); it passed 4 of 4 solo and 3 of 3 after `decor_guest_refused`. The
  scenario now watches four seconds: some moment shows one reward in both games, and neither ever shows two.
- **Flaky: `animal_festival_entry`** failed once (2026-12-10) waiting for the
  host to be free: the host was paused with no menu or scene open. Find what
  paused it if it comes back.

## 2. Release 1.6.2

On `main`, not tagged (`MT_PROTO` 29; contents in `AGENTS.md`, version
plan). **Not tagged until every mechanic is checked to work** (maintainer,
2026-12-11): every `docs/MECHANICS.md` row OK or a gap the maintainer
accepts, the manual scenarios included, and section 1 done. Then the release
checklist in `AGENTS.md`, and the maintainer's go-ahead.

Rows `docs/MECHANICS.md` marks untested: none (2026-12-12). Every row has a
scenario, a playtest look, or a reason from the code (marked "from the
code" in section 1: carrying an animal, date photos, fish spots). Other
mods are played by `mod_item_unknown` without a second mod. Jumps,
tool swings, swimming and being hurt were looked at and are fine; Fire
Breath's glow and flames and the fishing bobber and thread are now drawn for
the others (section 1).

Last full suite: 200/200 on `7c497f6` (2026-12-14, 4389 s, 882 assertions, `--retries 1`): the only first-attempt failures were the three-player
scenarios `animal_move_three_players` (a `title_join` timed out after 45 s), `night_drop_three_players` and `peer_guards` (a game exited while going
online: the kernel's out-of-memory kill, see the note in section 1); all passed on the retry. Every two-player scenario passed first time, including
`mine_enemy_floor`, `monsters_shared` and `tesserae_shared`, whose flakes were fixed today. The code includes the pet palette (`MT_PROTO` 29), the 32 px twin radius and the pickup-scan fix. The earlier 193/193 of 2026-12-12 predates mounts, bobber,
monster kills, pet, date photos and the spell glow. Section 1 and section 3 are done. Manual `child_farmhand`
passes (509 s). The quick tier takes about 2.5 min. Most of the remaining
time is real nights (about 18 s each in 46 scenarios) and scenes.

## 3. Decided (maintainer, 2026-12-12: apply the recommendations)

Done: 1 game versions refused (`game_version_refused`), 2 one player per
townsperson (`marry_same_townsperson`), 3 fire follows the host's setting
(`fire_fruit_tree_setting`), 5 night perks of every player
(`night_perk_farmhand`), 6 text chat (`chat_line`), 7 mod list differences
warn and unknown items are kept (`mod_item_unknown`), 11 the morning's
player steps on a later day, the town rank join change
(`town_rank_join`). Accepted as they are: 4 date photos (cosmetic, in the
README), 8 the shipping bin's even split. Later, not planned: 9 players on
the map and a host kick, 10 X50 option (b) (keep story mode on in the
farmhand save and skip only the world-changing scenes).

## 4. Known limits (README), not planned

`docs/MECHANICS.md` keeps these as Gap rows, each with a scenario showing
today's behaviour. Change one only when the maintainer asks.

- **The pet** is the host's; farmhands have none and see it drawn beside the
  host (`pet_host_only`, `pet_seen`) with the same coat (the pose carries its palette).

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

## Playthrough notes (2026-12-12, short)

A two-player look with real inputs (start, give items, walk, tool press,
screenshots of both screens): presence, name tags, the shared clock and the
toasts looked right. Not played end to end: the rig's fresh farm is overgrown
and the dev `give` fills the bar with identical tool icons, so real tilling,
planting and a full day were not reached. Do that by hand on a real save
before tagging; the gaps listed above (monsters, pet, mounts, spell glow,
fishing line, date photos) are what two players will notice first.

Second pass (same day): real swings and tool use for the guest, then tilled,
planted and watered cells, a night with both players through the real bed and
summary, and the next morning on both screens. Both screens showed the same
ground, the crop had grown one day on both, and the guest got "Caught up with
P1's world" after the night (a toast a guest sees every morning; maybe too
chatty). Mines and a rejoin were not played by hand (scenarios cover them).

Third pass: shared mine floor 1 looked identical on both screens (rocks, a
slime, the ladder), a rock broken by one player was gone on the other, and a
guest quit to the title and rejoined (back in the house, online, same day).
The idle host was knocked out by the slime and went through the clinic and the
summary while the guest kept playing: matches DESIGN (the clock never waits for
a scene), but the guest got no hint that the host was in the summary.
