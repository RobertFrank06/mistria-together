# Playtesting the rig game

`tools/playtest.py` lets a person or an AI session play the test rig's game
step by step: start one or two games that keep running, press the game's own
inputs, take a screenshot of one game, read its state. Scenarios
(`tools/gametest.py`) prove one thing each; this is for looking around:
"what does a farmhand actually see on a Saturday?"

![Two connected players, seen from the farmhand's game](ui/playtest_two_players.png)

## Use

```sh
tools/playtest.py start --players 2     # host on the farm, a farmhand joined
tools/playtest.py key p2 Down 45        # hold Down for 45 frames (60 = 1 s)
tools/playtest.py key p2 Interact       # a press
tools/playtest.py shot p2               # prints the PNG's path; open it to look
tools/playtest.py state p2              # position, room, clock, paused, online
tools/playtest.py cmd p1 '{"cmd": "tp", "room": "town", "x": 800, "y": 600}'
tools/playtest.py stop
```

`tools/playtest.py keys` lists the inputs: `Up Down Left Right Interact
SecondaryInteract UseTool UseToolCharged Journal Map Back ToolbarNext
ToolbarPrev TabRight TabLeft Jump Walk Ride Spell Click`. The game's menus
take the same inputs (arrows, `Interact`, `Back`, `TabLeft`/`TabRight`).

`cmd` sends any dev command from `mod/mt/gml/MtDev.gml` (teleport, gold,
time, bed, chests, ...), so a session can jump to the part it wants to see
and then play it by hand.

## How it works

- **Inputs** (`key`): the dev command wraps the game's `INPUT.begin_frame`.
  After the game reads the real keyboard each frame, the queued input is
  written into the same raw key arrays (`raw_keyboard`, `raw_mouse`) for the
  key bound to it. Every check the game makes (`pressed`, `check`,
  `released`) then sees a real key, so movement, collision, menus and tools
  behave as with a keyboard. Verified by `spike_playtest` (holding Right
  walks the player; the journal key opens the journal).
- **Screenshots** (`shot`): this game runtime has no `screen_save` or
  `surface_save`, so the picture is taken from outside with `gamescopectl
  screenshot`. Each rig game runs under its own headless gamescope; the tool
  finds that game's display (`GAMESCOPE_WAYLAND_DISPLAY`) in its process tree
  (`gametest.game_screenshot`).
- **State**: the mod's `dev_state.json`, as in the scenarios.

## Limits

- The same isolation as the rig: its own game copy, saves and ports; it never
  touches the real game. Do not run it while `tools/gametest.py` runs (the
  runner refuses while playtest companions are up), and `stop` it afterwards.
- On an 8 GB machine two games are the limit.
- No mouse position: `Click` presses the button where the cursor is. Tools
  aim where the player faces, as on a keyboard without a mouse; check this
  before relying on it for planting rows.
- It is a test copy of the game with the dev hooks in; release packages
  replace `MtDev.gml` with a stub, so none of this ships to players.
- Not an MCP server yet: a session runs the commands with its shell. An MCP
  wrapper would only call this script.
