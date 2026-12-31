# To do

What is wrong and what is missing, most important first in each part. How to work on it is
in [AGENTS.md](AGENTS.md). A finished task is deleted from here.

## Bugs

None known.

## Rough edges

- Loading a very big farm (1400 objects, 60 chests) still stops a farmhand's game for about
  0.1 s, each morning and when a building is done.
- Starting the game again while an update is going in, without the line in Steam's launch
  options: the game may start with half of it.

## Decided, not built yet

The rules are in DESIGN.md, the whole list in docs/MECHANICS.md (decisions of 2026-12-31).

- The host can kick a player, or ban one and undo it, in the Multiplayer panel.
- Out of health: the clinic scene, then awake at home at once, the same day, with 75 % health
  and three quarters of the stamina that was left.
- A story scene plays only for the players in the same place; the others get its result.
- Quest items go to the players who were there. Items the story needs go to everyone, also to
  who was offline.
- Time stands still while every player has a menu open.
- Crafting that takes time moves the clock for everyone; only the crafter sees the animation.
- Farmhands can upgrade the house.
- Overnight ranching experience and coat colours for every player online.
- With separate money the shipping bin pays whoever put the item in (now: split evenly).

## Not tested yet

- More than ten players at once in the game.
- The main story played by hand from start to end with two players. The test skips the scenes.
- More than one in-game week in a row of ordinary play, and other seasons than spring.
- Festivals other than the Spring Festival played by hand with two players (tests only pass
  through their days).
- The game crashed once in the Spring Festival's first-place scene ("there was no conversation
  going"), in a test under load. Never again since.
- The fixes to how other players are drawn, and two of the fixes to how the world is sent, have
  no test of their own (drawing 2-6, 8, 9 and world 6, 7 of the 2026-12-27 review).
- The test `night_perk_farmhand` fails now and then: the farmhand ends up 8 pixels beside its spot.
- The test `host_new_day` failed once in a big run, never alone.

## Needs real computers or accounts

- A Steam friend's farm showing up in the Join list without an invitation (it did not in 1.7.1).
- "Join Game" in Steam's friends list. Inviting from the game works.
- Accepting an invitation while the game is closed. Not built for Windows and macOS.
- On Windows: does the helper start and stop with the game? Why was it off in 1.7.0?
- The first automatic update on Windows.
- The line in Steam's launch options, with real Steam, on Linux and Windows.
- Whether Steam shows the game as running for up to 40 s after it was closed.
- A real controller.
- Steam installed as Flatpak or Snap: probably does not work.
- How much of the processor the mod uses on Windows.

## Later

- A server: the game runs without a window and hosts a farm by itself, with nobody playing
  the host.

## Stays as it is

- The pet is the host's.
- What a farmhand learned on a day it crashed (skills, hearts, quests) is lost, as in the
  game alone. Its items and gold are not.
- On a slow connection chat and pickups wait while the farm is being sent: half a second at
  1 Mbit/s.
- Each player's own: date photos, fish, daily shop items.
- Everyone in a session is trusted: the mod does not protect against a cheating friend.
