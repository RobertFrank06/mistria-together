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

- **Game 1.0.9 (first: the mod cannot run on it yet).** Steam updated the game on
  2026-12-18; everything so far was tested on 1.0.8. Known from comparing the
  scripts: the archive has no `assets/` folder at its root any more, the constant
  `OBJECT_CELL_SIZE` is gone (the mod has its own `MT_CELL` now), large item
  stacks drop as several items (`split_item_stacks`), and saves have a new
  `tallies` file. MOMI 0.19.1 or newer is needed. To do: a rig on 1.0.9 with that
  MOMI, the full suite, `minInstallerVersion`, the README, the pinned MOMI in the
  workflows, and the line references in `AGENTS.md`.
- **Join through Steam** (`DESIGN.md` section 14). Steps, each its own commit:
  1. *Proof, before any other code:* a small program next to the running game,
     under the game's app id (2142790), with two Steam accounts that own it. Does
     Steam accept a second program; do messages arrive; which of the two programs
     gets the "Join Game" request; what happens to it when the game was not
     running (Steam then passes the address to the game's command line)? Try
     Linux, Proton and Windows. It must connect to Steam only while the game
     runs, or the player shows as playing all day.
  2. A Steam transport in the companion beside TCP/UDP: reliable messages for what
     goes over TCP, unreliable ones for movement. Rust library: `steamworks`.
     Check how large a message may be (worlds are sent in parts).
  3. Friends only by default. The password still applies; anyone who owns the
     game could otherwise try to connect.
  4. Menu: hosting Steam friends in the Join tab, **Invite friends** in the F9
     panel. A failed Steam connection says so and offers the address way.
  5. README, only when it ships. Steam cannot be tested in the rig: the transport
     needs a stand-in for the tests, and one real session by hand.
- **Play it by hand** on a copy of a real save, two people, a full in-game
  week. The rig drives the game through test commands and never did this; it is
  the last thing before the tag.
- **Watch: `animal_festival_entry`** failed once (2026-12-10): the host was
  paused with no menu or scene open. Find what paused it if it comes back.
- **Slow computers.** Playback of another player assumes both games run 60
  steps a second. In simulation a sender at 30 to 45 a second is drawn late and
  unevenly; the fix (measure the sender's pace over the last seconds) works
  there. Check on a real slow machine that the game drops steps before adding it.
- **Enemy floor's chest, one hit apart.** `mine_enemy_floor` failed once in a
  full run (2026-12-27): the reward chest had 10000 hit points for the host and
  9999 for the farmhand, for 15 s. Harmless to players, cause not found:
  `mine_chest_hit` hits a chest directly and passes.
- **Keep waiting after the host quit.** A host that quits without sleeping and
  hosts again is back at its last save; a farmhand that chose "Keep waiting" and
  returns in the same game keeps what it took or bought that day (its gold too,
  if it last changed less than 40 s before the host went). Decide: offer
  only "Back to title" when the host left on purpose? Found by reading.
- **Both drop at the summary (relay).** If the host's connection drops too while
  everyone sits at the summary and all return before anyone goes on, the night is
  announced a second time with an empty bin. Narrow; found by reading.
- **Lost answer.** A Tesserae Tree's answer lost in a drop uses the tree up without
  coins; a lost `rg` leaves that day's renown out of the farm's rank.
- **Findings of the 2026-12-27 reviews** (`review-notes/*.md`, each with steps, fix
  and test idea; from reading, not reproduced). First: a farmhand who leaves at the
  summary loses the day while the host's world keeps it (saves S1); the ledger is per
  farm, not per save file (saves S4, S5); two town quests with one turn-in box and
  festival turn-ins that empty shared chests (story S1, S2); a
  tool that vanishes before its swing ends (drawing 7).
  Done: bridge 1, 3a and 5, night N1 to N4, saves S2 and S3, world 1 to 5, story S3, hub H1 to H3,
  drawing 1 to 6 and 8 (only 1 has its own scenario).
- **A won mine fight comes back.** Going down to the enemy floor again the same day
  starts the fight and its reward anew. An attempt to put an ordinary room there sent
  the player to the Priestess's quarters in the rig and was taken out; the cause is
  not known.
- **Two perk rooms on one floor.** A treasure and a ritual room (or two different
  ones) that two players' perks put on the same floor number count as one room, so
  changes cross between them. Rare; found by reading.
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

## 2. Release 1.6.2

On `main`, not tagged (contents in `AGENTS.md`, version plan). **Not tagged
until every mechanic is checked to work** (maintainer, 2026-12-11): every
`docs/MECHANICS.md` row OK or a gap the maintainer accepts, the manual
scenarios included, and section 1 done. Then the release checklist in
`AGENTS.md`, and the maintainer's go-ahead.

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
