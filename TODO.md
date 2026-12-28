# To do

What is wrong and what is missing, most important first in each part. How to work on it is
in [AGENTS.md](AGENTS.md). A finished task is deleted from here.

## Bugs

- A farmhand whose game crashes loses its day, but the farm keeps it: items can be lost or doubled.
- When the host quits without sleeping, a farmhand keeps what it took or bought that day:
  items and gold can double. The same after "Keep waiting".
- A farmhand can save at the bedside diary and gets "Save Complete!", but that save can never be
  loaded or joined with.
- What a monster throws is seen only by the player it is thrown at.
- The mimic and the rock stack are not the same monster for both players. Neither are monsters
  that appear later (a split, a summon).
- A treasure room and a ritual room on the same floor number count as one room: changes in one
  show up in the other.
- Monsters killed in those special rooms stay alive for the other player.
- Two players who fell the same tree or break the same rock at the same moment both get the drops.
- Animals do not get their hearts for being outside when only a farmhand is on the farm.
- A Tesserae Tree gives no coins when the connection drops at the wrong moment.
- A day's town rank points can be lost when the connection drops at the wrong moment.
- The host once stood paused at the animal festival with no menu open (`animal_festival_entry`,
  2026-12-10). Cause unknown.
- If both players lose the connection at the night summary, the shipping bin can pay nothing
  (only with an own server).

## Rough edges

- Joining shows two messages that say the same: "Loaded P1's world" and "Joined P1's farm".
- The window before joining says the same twice: "P1 Farm", then "P1's farm."
- After going into a house together both players stand on the same spot, so one hides the other.
- Loading the farm freezes a farmhand for half a second, each morning and when a building is done.
- On a slow connection chat, pickups and chests wait while the farm is being sent.
- On a slow computer the other player probably moves late and unevenly.
- The menu may give up on a friend's farm (13 s) before Steam's first answer comes.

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
- The bedside diary for farmhands: hide it, or make that save count?
- Town repairs: every player has the quest, but the donation box is shared. Share the quest too?
- Show the other players on the map?
- Let the host kick a player?

## Stays as it is

- The pet is the host's.
- With separate money the shipping bin is split evenly, whoever put things in.
- Each player's own: date photos, fish, daily shop items.
- Everyone in a session is trusted: the mod does not protect against a cheating friend.
