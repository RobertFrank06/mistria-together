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
- **Animal Festival judging crashes the game's textbox**
  (`animal_festival_scene`, manual). The scenario reaches the judging as a
  player does (sleep into Winter 10, enter the host's hen, talk to Josephine
  at `town/af_podium`, turn the quest in, press Start); the scene starts in
  both games, then the game stops with `TextboxMenu.gml:979` or `:1195` ("the
  impossible happened"). A solo game with no session did the same, 5 of 5.
  Find out whether the `festival_enter` shortcut, the textbox driving
  (`textbox_next`) or the game causes it: by hand with the playtest tools in
  a solo game first. (`child_farmhand` hit the same assert when dev commands
  were read every frame; they are now read every 6th frame during scenes.
  Retried with that on 2026-12-11: still crashes, at `TextboxMenu.gml:979`
  from `Std.gml:213` `__close_textbox`, i.e. the scene closes a textbox that
  is already hidden. Look for what closed it first: the scenario's
  `textbox_next` / `popup_close`, or the game.)
- **Flaky: `animal_festival_entry`** failed once (2026-12-10) waiting for the
  host to be free: the host was paused with no menu or scene open. Find what
  paused it if it comes back.

## 2. Release 1.6.2

On `main`, not tagged (`MT_PROTO` 16; contents in `AGENTS.md`, version
plan). **Not tagged until every mechanic is checked to work** (maintainer,
2026-12-11): every `docs/MECHANICS.md` row OK or a gap the maintainer
accepts, the manual scenarios included, and section 1 done. Then the release
checklist in `AGENTS.md`, and the maintainer's go-ahead.

Last full suite: 169/170 on `72f54d2` (67 min); the failure is fixed
(`f648a68`). Manual `child_farmhand` passes (`2d952ee`).

## 3. Decisions for the maintainer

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
