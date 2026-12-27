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

- **Join through Steam** (`DESIGN.md` section 14). Built: the tunnel, friends in
  the Join tab, invitations, "Join Game" while the game runs (`steam_menu` and
  `companion/tests/tunnel.rs`, both with a stand-in for Steam). Steam does accept
  the companion as a second program under the game's app id. Open:
  1. **The real test**, two accounts that own the game: `mistria-together
     steam-test` on both, one with `--to steam:<the other's address>`. Do messages
     arrive, does the farm show up for the friend, which program gets "Join Game"?
     Then a real session. Linux, Proton and Windows.
  2. "Join Game" or an invitation while the game is not running: on Linux the
     companion reads the friend from the game's command line (`steam.rs`
     `launch_join`; not tried with a real start by Steam). Windows and macOS need
     another way: Steam's `GetLaunchCommandLine`, if it answers a second program.
- **Play it by hand** on a copy of a real save, two people, a full in-game
  week. The rig drives the game through test commands and never did this; it was
  not done before 1.6.2 was released.
- **Watch: `animal_festival_entry`** failed once (2026-12-10): the host was
  paused with no menu or scene open. Find what paused it if it comes back.
- **Slow computers.** Playback of another player assumes both games run 60
  steps a second. In simulation a sender at 30 to 45 a second is drawn late and
  unevenly; the fix (measure the sender's pace over the last seconds) works
  there. Check on a real slow machine that the game drops steps before adding it.
- **Enemy floor's chest, one hit apart.** A monster's blow can take a hit point off
  the locked reward chest in one game only; a chest more than 12 cells from the
  player is not looked at, so it is never sent. Harmless (10000 hit points). Fix:
  set the hit points of `dungeon_only` chests back to full in `mt_mines_tick`.
- **Keep waiting after the host quit.** A host that quits without sleeping and
  hosts again is back at its last save; a farmhand that chose "Keep waiting" and
  returns in the same game keeps what it took or bought that day (its gold too,
  if it last changed less than 40 s before the host went). Decide: offer
  only "Back to title" when the host left on purpose? Found by reading.
- **Both drop at the summary (only with a relay server, low priority).** If the host's connection drops too while
  everyone sits at the summary and all return before anyone goes on, the night is
  announced a second time with an empty bin. Narrow; found by reading.
- **Lost answer.** A Tesserae Tree's answer lost in a drop uses the tree up without
  coins; a lost `rg` leaves that day's renown out of the farm's rank.
- **Findings of the 2026-12-27 reviews** (`review-notes/*.md`, each with steps, fix
  and test idea; from reading, not reproduced). Open: a farmhand
  whose game crashes loses its day while the host's world keeps it, and one that
  left properly keeps its day when the host then quits without sleeping, which can
  double or lose an item (rest of saves S1). Saving a farmhand during the day is no
  fix by itself: the host going back to its morning is far more common than a crash.
  It needs both saves to say which morning they belong to. All others are done. Without a scenario of their
  own: drawing 2 to 6, 8 and 9, world 6 and 7. Not tried on Windows: stopping only
  the daemon when installing (bridge 7).
- **A won mine fight comes back.** Going down to the enemy floor again the same day
  starts the fight and its reward anew: the mod puts the host's saved floor list back
  on every trip, while the game leaves enemy floors out of a second one. Fix: remember
  won floors for the day and, in `dungeon.floor_built` (before `on_room_start`), set
  `current_level().impl` to `Standard` for them, which keeps the room. (Putting another
  room there picked the Priestess's quarters, which is marked `Standard` too.)
- **Two perk rooms on one floor.** A treasure and a ritual room (or two different
  ones) that two players' perks put on the same floor number count as one room, so
  changes cross between them. Rare; found by reading.
  Also: kills in such rooms are never sent (`mt_mines_monsters_tick` returns below 0).
  Fix: put the room's kind and id into `mt_mines_room` (bump `MT_PROTO`).
- **Other players are drawn 7 frames late at least** (`smoothing_frames`). 5 may do on
  a good line; compare with `spike_lag` first. The config file keeps the old default.
- **Town repairs together.** Each player has the repair quests for themselves but
  the donation box is shared; a box handed in by another player is put back empty
  for whoever still has the quest (`quest_box_shared`). Sharing the quests
  themselves would need a rule in `DESIGN.md`. Decide.
- **Loading a world freezes a farmhand.** 0.5-0.6 s on a big farm (1400 objects, 60
  chests), each morning and when a building is finished; the host writes its farm in
  90 ms (`spike_big_farm`). Slicing the load would show a half-loaded world.
- **World transfer before small messages.** On a slow line chat, pickups and chests
  wait for a world being sent. Sending them first would let a change overtake the
  snapshot that lacks it (animals, museum have no `ws` check): needs care.
- **Animals' outdoor hearts.** The game gives them when an animal appears on a
  player's own farm (`obj_player_animal.gml:375`). When only a farmhand is on
  the farm that day, the host's animals do not get them. Found by reading.
- **An animal moved right after a world loads.** Let out or brought in within the
  second before `mt_progress_animals_scan` first looks, it is not told to the others
  (likely why `animals_outside_shared` failed once in the 1.6.2 full run and then
  passed five times). Fix: take the first look when the world is applied.
- **Two last blows.** Two players who fell the same tree or break the same rock
  within one network delay both get the drops. Found by reading; no small fix.
- **Shared-wallet debt** is now kept by farmhand instead of player number, and
  a change refused because somebody stands there waits 30 minutes instead of
  30 seconds: no scenario for either yet.
- **Shared mines, drops.** README and MECHANICS say a monster's drops go to its
  killer, DESIGN section 8 calls monsters local: check in the game who can pick
  them up, then make the three agree.
- Three-player scenarios need more than 8 GB of memory (the kernel kills the
  third game); `--retries 1` gets past it.

## 2. After release 1.6.2

Released on 2026-12-27 on the maintainer's word, before the two checks at the top of
section 1: a real session between two Steam accounts, and a week played by hand. Do
those first; fixes go into `1.6.3`.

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
- **X25 (perf baseline).** Sync costs on a new farm: 0.35-0.5 ms a frame, the
  signature scan 1.3-1.5 ms every 40th frame, 13 ms on entering the farm.
  The host builds a snapshot in 5 ms slices; only the farm is written in one
  go (its terrain code changes live map tiles), 50-110 ms: the log line gives
  the longest frame. A guest loads one in 330-490 ms, a third of it the farm.
  Keeping unchanged rooms would only help when a building is finished during
  the day, at the risk of stale rooms: not done. A note to compare against,
  not a bug.
- **X13 (security note).** The hub moves a player's UDP traffic to any address
  that sends a datagram with that player's token. Kept as a note: everyone in
  a session is trusted (README).

## Playtesting

`tools/playtest.py` and its MCP server (`docs/PLAYTEST.md`): look at what a
farmhand sees before writing a scenario for it. New game systems found get a
row in `docs/MECHANICS.md` and a scenario.

## Playthrough notes

Looked at with real inputs (2026-12-12): presence, name tags, the clock,
toasts, tilling, planting, a night through the real bed and summary, the next
morning, a shared mine floor, a quit and rejoin. All matched on both screens.
