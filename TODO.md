# To do

What is wrong and what is missing, most important first in each part. How to work on it is
in [AGENTS.md](AGENTS.md). A finished task is deleted from here.

## Bugs

- The host once stood paused at the animal festival with no menu open (`animal_festival_entry`,
  2026-12-10). Cause unknown, not seen since.

## Rough edges

- Loading the farm still stops a farmhand's game for about 0.15 s, each morning and when a
  building is done.
- On a slow computer the other player probably moves late and unevenly.

## Not tested yet

- Playing on by hand: a full in-game week, and the main story with two players. Only single days
  and single scenes were played.
- Shops, festivals, fishing and animals played by hand with two players.
- Offering items at a seal with two players.
- Debt with a shared wallet.
- The fixes to how other players are drawn, and two of the fixes to how the world is sent, have
  no test of their own (drawing 2-6, 8, 9 and world 6, 7 of the 2026-12-27 review).
- The test `night_perk_farmhand` fails now and then: the farmhand ends up 8 pixels beside its spot.
- The docs say a monster's drops go to whoever killed it. Can the other player pick them up?

## Needs real computers or accounts

- Joining, inviting and "Join Game" between two real Steam accounts.
- Accepting an invitation while the game is closed. Not built for Windows and macOS.
- 1.7.1 on Windows: does the helper start and stop with the game? Why was it off in 1.7.0?
- The first automatic update on Windows.
- The line in Steam's launch options, with real Steam, on Linux and Windows.
- Whether Steam shows the game as running for up to 40 s after it was closed.
- A real controller.
- Steam installed as Flatpak or Snap: probably does not work.
- How much of the processor the mod uses on Windows.

## Decide first

- After the host quit on purpose: still offer "Keep waiting", or only "Back to title"?
- Town repairs: every player has the quest, but the donation box is shared. Share the quest too?
- Show the other players on the map?
- Let the host kick a player?

## Stays as it is

- The pet is the host's.
- What a farmhand learned on a day it crashed (skills, hearts, quests) is lost, as in the
  game alone. Its items and gold are not.
- On a slow connection chat and pickups wait while the farm is being sent: half a second at
  1 Mbit/s.
- With separate money the shipping bin is split evenly, whoever put things in.
- Each player's own: date photos, fish, daily shop items.
- Everyone in a session is trusted: the mod does not protect against a cheating friend.
