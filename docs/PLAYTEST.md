# Playtesting the rig game

`tools/playtest.py` lets a person or an AI session play the test rig's game:
start one or two games that keep running, press the game's own inputs, move
and click the mouse, walk to a spot, look at one or both screens, read the
state. `tools/playtest_mcp.py` offers the same as MCP tools, so an AI
session (Claude Code, Codex) calls them directly and gets the screenshot back
with every action. Scenarios (`tools/gametest.py`) prove one thing each; this
is for looking around: "what does a farmhand actually see on a Saturday?"

![The farmhand's screen (left; the red ring is the mouse) and the host's](ui/playtest_two_players.png)

## As MCP tools (AI sessions)

`.mcp.json` registers the server `mistria-playtest` for this project. Claude
Code asks once to allow it, and it loads when a session starts. Its tools:

| Tool | Does |
| --- | --- |
| `start` | boot the games (`players` 1 or 2; with 2, p1 hosts on the farm and p2 joins as a farmhand); 30 s to 2 min |
| `press` | inputs in turn: `"Right*30 Interact"`, `"Up+Right*20"` (both held), `"wait*30"`; 60 frames = 1 s |
| `mouse` | put the cursor on a room position (as `state` reports) or a screen pixel, optionally click `left`/`right` |
| `walk_to` | walk to a room position with the arrow inputs; says if it arrived, or why not (blocked, room changed, paused) |
| `look` | screenshot one game, or several side by side |
| `clip` | a few screenshots over some seconds in one picture, to see movement |
| `state` | room, position, time, paused, online, cursor, camera, the other players |
| `wait` | real seconds, or until the game clock reads a time (`"9:00"`) |
| `dev_command` | any dev command from `mod/mt/gml/MtDev.gml` (teleport, clock, gold, ...) |
| `stop` | stop the games |

`press`, `mouse`, `walk_to` and `wait` answer with a screenshot and the state
unless `look` is false, so one call is "do this, then show me".

## From the shell

```sh
tools/playtest.py start --players 2           # host on the farm, a farmhand joined
tools/playtest.py press p2 "Down*45 Interact" # hold Down 45 frames, then press Interact
tools/playtest.py walk p2 900 700             # walk to that room position
tools/playtest.py mouse p2 920 700 --click left        # aim at a tile, use the tool
tools/playtest.py mouse p2 480 368 --screen --click left  # click a menu button
tools/playtest.py look p1 p2                  # both screens side by side; prints the PNG path
tools/playtest.py clip p2 --seconds 2         # 6 frames over 2 s in one picture
tools/playtest.py state p2
tools/playtest.py wait p2 --until 9:00
tools/playtest.py cmd p1 '{"cmd": "tp", "room": "town", "x": 800, "y": 600}'
tools/playtest.py stop
```

`tools/playtest.py keys` lists the inputs: the arrows, `Interact`,
`SecondaryInteract`, `UseTool`, `UseToolCharged`, `Journal`, `Map`, `Back`,
`ToolbarNext`/`ToolbarPrev`, `Slot0`-`Slot9`, `TabLeft`/`TabRight`, `Jump`,
`Walk`, `Ride`, `Spell`, `Click`, `PickUpOne`, `Throw`,
`RotateLeft`/`RotateRight`. Menus take the same inputs, or the mouse.

## How it works

- **Inputs** (`press`): the dev command `key` wraps the game's
  `INPUT.begin_frame`. After the game reads the real keyboard each frame, the
  queued inputs are written into the same raw key arrays for the key bound to
  each, so every check the game makes (`pressed`, `check`, `released`) sees a
  real key: movement, collision, menus and tools behave as with a keyboard.
- **Mouse** (`mouse`): each rig game runs under its own headless gamescope,
  which has its own X server. The tool moves a real pointer there with XTest
  (`libXtst`, through `ctypes`) and clicks it, so the game reads a real mouse.
  The X display's name is read from the game binary's own environment, never
  from the desktop: the tool refuses a display that is the desktop's or
  larger than 1920x1080. Room positions become screen pixels from the camera
  the game reports (`cam` in the dev state); the tool waits for the camera to
  stop easing, aims, checks where the game's cursor landed (`mouse`) and
  corrects. The game's cursor is not in screenshots, so `look` draws a red
  ring where it points once the mouse was used.
- **Walking** (`walk_to`): holds the arrow inputs toward the target in short
  steps, re-reading the position each time; when it stops getting closer it
  side-steps, and gives up after six tries.
- **Screenshots** (`look`, `clip`): this game runtime has no `screen_save`
  or `surface_save`, so the picture is taken from outside with `gamescopectl
  screenshot` on that game's own display, and joined with ImageMagick.
- **State**: the mod's `dev_state.json` (written every 15 frames), as in the
  scenarios, plus the cursor, camera and room name for the bridge.
- **MCP**: `tools/playtest_mcp.py` is newline-delimited JSON-RPC on
  stdin/stdout with no dependencies; it calls the functions in
  `tools/playtest.py`.

`spike_playtest` (`tools/gametest.py run spike_playtest`) checks the bridge:
holding a key walks, two keys at once walk diagonally, the game's cursor lands
where the mouse was put, the journal key opens the journal, screenshots work.

## Limits

- The same isolation as the rig: its own game copy, saves and ports; it never
  touches the real game. Do not run it while `tools/gametest.py` runs (the
  runner refuses while playtest companions are up), and `stop` it afterwards.
- On an 8 GB machine two games are the limit.
- It is a step-by-step player, not a live one: each call takes a fraction of
  a second to a few seconds, and the screen is seen in snapshots. Fast combat
  is hard to play this way.
- To cast a fishing rod: give it (`give` with `fishing_rod_worn`), stand on dry
  land at the water's edge, close the Fishing tutorial popups (click `Next`
  until it ends: the button sits at x 485 on the first page and x 561 after),
  click the rod's toolbar slot with `mouse --screen --click left`, then click
  the water with `mouse` (the tool keys and the game's own use function from a
  dev command start no cast).
- A door opens first: press `Interact`, wait about 25 frames, then walk through it.
- On day one the game itself has no "Sleep" at the bed; `cmd` with
  `{"cmd": "bed", "action": "sleep"}` lies down as the button does.
- `{"cmd": "pos", "x": ..., "y": ...}` puts a player on a spot in the same room, also
  inside a wall: look afterwards.
- `MT_RIG=<folder>` before the shell command plays another rig (another game version);
  the MCP tools use the default one.
- `walk_to` goes in straight lines with simple side-steps: around a building
  or a fence, walk to a point beside it first.
- Linux only (gamescope, X). It is a test copy of the game with the dev hooks
  in; release packages replace `MtDev.gml` with a stub, so none of this ships
  to players.
