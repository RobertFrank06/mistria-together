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
  - *Date photos hung by a farmhand* (from the scripts, no scenario; rows
    "Date photos" in `docs/MECHANICS.md`): a placed photo keeps only an index
    into its owner's `DATE_PHOTOS`, so another player viewing it sees their
    own photo at that index, or a placeholder; never a crash. The house is
    shared, so a photo a farmhand hangs at home is seen by everyone. Low priority:
    either send the photo itself with the object, or show the frame only to
    players who are not its owner.
  - *A spell's look is not drawn for the others* (looked at with the
    playtest tools, no scenario): during Fire Breath the caster glows and
    breathes fire in their own game, and the others see them standing idle;
    the fire's effect on objects is shared (`fire_breath_shared`). The pose
    carries only the base animation, and the breath is drawn by the caster's
    own spell state (`AriFsm.gml`, `emit_fire`). Cosmetic: send the active
    spell in `ps` and draw its glow and fire on the other players' copy.
    Tried (2026-12-12, reverted): `ps` field for the glow and the ghost's
    `par.blend` set as `emit_fire` does (`obj_ari.gml:1517`); the host's
    screen showed no glow on the farmhand's copy, and item popups from the
    burnt objects kept pausing the host, so it was not shown to work. The
    puffs are `obj_fire_breath` instances with damage: not to be created on
    a copy. Try again in an empty room with the popups closed.
  - *A cast fishing line is not drawn for the others* (looked at with the
    playtest tools, 2026-12-12): the caster sees the line and the bobber in
    the water, the others see them holding the rod up and nothing in the
    water. The line and bobber are the caster's own fishing objects
    (`FishFsm.gml`), which are never sent. Cosmetic: send the bobber's cell
    while fishing and draw a line and bobber for the other players' copy.
    Looked at (2026-12-12): no GML draws a line (no `draw_line` or
    primitive call in the scripts), so it is probably part of the cast
    sprites; `obj_bobber` has its own state machine, fish attraction and
    `FISHING` subscription, so it must not be created on another player's
    copy. A plain sprite at the bobber's position is the safe way; the line
    needs the rig to cast one and a screenshot to compare.
- **Flaky: `mine_enemy_floor`** failed 1 of 5 runs (2026-12-12) at "the
  host's win does not end the farmhand's fight": the farmhand's game showed
  kind "" with the closing scene running (`pause` 1, no monsters), i.e. its
  fight was already over when the check ran. Look at the scenario's timing
  if it comes back.
- **Flaky: `animal_festival_entry`** failed once (2026-12-10) waiting for the
  host to be free: the host was paused with no menu or scene open. Find what
  paused it if it comes back.

## 2. Release 1.6.2

On `main`, not tagged (`MT_PROTO` 22; contents in `AGENTS.md`, version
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

Last full suite: 193/193 on `822bb09` (2026-12-12; `animal_move_three_players`,
`mine_enemy_floor` and `peer_guards` each failed once and passed on retry:
the first two on memory or timing, see their notes). Section 1 and section 3
are done. Manual `child_farmhand`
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
