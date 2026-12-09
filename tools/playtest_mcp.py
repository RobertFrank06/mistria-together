#!/usr/bin/env python3
"""MCP server (stdio) for tools/playtest.py: lets an AI session play the rig
game with tool calls. Every action can answer with a screenshot, so one call
is "do this, then show me".

Registered for this project in `.mcp.json`. No dependencies: the protocol is
newline-delimited JSON-RPC 2.0 on stdin/stdout. See docs/PLAYTEST.md.
"""
import base64
import json
import os
import sys
import traceback
from pathlib import Path

sys.path.insert(0, str(Path(__file__).resolve().parent))
import playtest as pt  # noqa: E402

# The protocol owns stdout. Anything else that prints (the rig helpers, child
# processes) goes to stderr.
_OUT = os.fdopen(os.dup(1), "w", buffering=1)
os.dup2(2, 1)
sys.stdout = sys.stderr

GAME = {"type": "string", "description": "p1 (the host, or the only game) or p2 (the farmhand)",
        "default": "p1"}
LOOK = {"type": "boolean", "default": True, "description": "answer with a screenshot afterwards"}

TOOLS = [
    {"name": "start",
     "description": "Boot rig games that keep running. players=2: p1 hosts on the farm and p2 joins "
                    "as a farmhand. Takes 1-2 minutes. Never while tools/gametest.py runs.",
     "inputSchema": {"type": "object", "properties": {
         "players": {"type": "integer", "enum": [1, 2], "default": 1},
         "farm": {"type": "boolean", "default": True, "description": "put p1 on the farm"}}}},
    {"name": "stop", "description": "Stop the playtest games.",
     "inputSchema": {"type": "object", "properties": {}}},
    {"name": "press",
     "description": "Press the game's own inputs, in turn. Steps are separated by spaces: "
                    "'Right*30' holds Right for 30 frames (60 = 1 s; default 2), 'Up+Right*20' holds "
                    "both, 'wait*30' waits. Inputs: " + " ".join(pt.KEYS) + ". Menus take the same "
                    "inputs (arrows, Interact, Back, TabLeft/TabRight).",
     "inputSchema": {"type": "object", "required": ["inputs"], "properties": {
         "game": GAME, "inputs": {"type": "string"}, "look": LOOK}}},
    {"name": "mouse",
     "description": "Move the game's mouse (a real X pointer in that game's own display) to a room "
                    "position (the coordinates state reports) or a screen pixel (960x540), and "
                    "optionally click. Tools aim at the tile under the cursor; right-click talks or "
                    "interacts.",
     "inputSchema": {"type": "object", "required": ["x", "y"], "properties": {
         "game": GAME, "x": {"type": "number"}, "y": {"type": "number"},
         "space": {"type": "string", "enum": ["room", "screen"], "default": "room"},
         "click": {"type": "string", "enum": ["left", "right", "middle"]},
         "look": LOOK}}},
    {"name": "walk_to",
     "description": "Walk the player to a room position with the arrow inputs, steering on its "
                    "position and side-stepping when blocked. Says whether it arrived and why not.",
     "inputSchema": {"type": "object", "required": ["x", "y"], "properties": {
         "game": GAME, "x": {"type": "number"}, "y": {"type": "number"},
         "tolerance": {"type": "number", "default": 6}, "look": LOOK}}},
    {"name": "look",
     "description": "Screenshot one game, or several side by side (left to right as listed).",
     "inputSchema": {"type": "object", "properties": {
         "games": {"type": "array", "items": {"type": "string"}, "default": ["p1"]}}}},
    {"name": "clip",
     "description": "Several screenshots over a few seconds in one picture (rows of 3, read left to "
                    "right, then down): to see movement, an animation or a scene.",
     "inputSchema": {"type": "object", "properties": {
         "game": GAME, "seconds": {"type": "number", "default": 2},
         "frames": {"type": "integer", "default": 6}}}},
    {"name": "state",
     "description": "Where the player is (room, x, y), the time, paused, online, the cursor, the "
                    "camera, the other players. all=true: the whole dev state.",
     "inputSchema": {"type": "object", "properties": {
         "game": GAME, "all": {"type": "boolean", "default": False}}}},
    {"name": "wait",
     "description": "Wait real seconds, or until the game clock reads a time (until='9:00').",
     "inputSchema": {"type": "object", "properties": {
         "game": GAME, "seconds": {"type": "number"}, "until": {"type": "string"}, "look": LOOK}}},
    {"name": "dev_command",
     "description": "Send a dev command from mod/mt/gml/MtDev.gml, e.g. {\"cmd\": \"tp\", \"room\": "
                    "\"town\", \"x\": 800, \"y\": 600}, {\"cmd\": \"clock\", \"set\": 32400}, "
                    "{\"cmd\": \"gold\", ...}. Jump to the part to look at, then play it.",
     "inputSchema": {"type": "object", "required": ["command"], "properties": {
         "game": GAME, "command": {"type": "object"}, "look": {"type": "boolean", "default": False}}}},
]


def text(v):
    return {"type": "text", "text": v if isinstance(v, str) else json.dumps(v, indent=1)}


def image(path):
    return {"type": "image", "mimeType": "image/png",
            "data": base64.b64encode(Path(path).read_bytes()).decode()}


def after(game, look, result):
    out = [text(result)]
    if look:
        out.append(text(pt.summary(game)))
        out.append(image(pt.look([game])))
    return out


def run_tool(name, a):
    g = a.get("game", "p1")
    look = a.get("look", True)
    if name == "start":
        return [text(pt.start(int(a.get("players", 1)), bool(a.get("farm", True))))] + \
            [image(pt.look(pt.running()))]
    if name == "stop":
        return [text(pt.stop())]
    if name == "press":
        return after(g, look, pt.press(g, a["inputs"]))
    if name == "mouse":
        return after(g, look, pt.mouse(g, a["x"], a["y"], a.get("space", "room"), a.get("click")))
    if name == "walk_to":
        return after(g, look, pt.walk_to(g, a["x"], a["y"], a.get("tolerance", 6)))
    if name == "look":
        games = a.get("games") or ["p1"]
        return [text([pt.summary(n) for n in games]), image(pt.look(games))]
    if name == "clip":
        return [image(pt.clip(g, float(a.get("seconds", 2)), int(a.get("frames", 6))))]
    if name == "state":
        return [text(pt.game(g).state() if a.get("all") else pt.summary(g))]
    if name == "wait":
        return after(g, look, pt.wait(g, a.get("seconds"), a.get("until")))
    if name == "dev_command":
        return after(g, a.get("look", False), pt.dev(g, a["command"]))
    raise pt.PlayError(f"unknown tool {name}")


def reply(id_, result=None, error=None):
    msg = {"jsonrpc": "2.0", "id": id_}
    if error is not None:
        msg["error"] = error
    else:
        msg["result"] = result
    _OUT.write(json.dumps(msg) + "\n")
    _OUT.flush()


def handle(msg):
    method = msg.get("method")
    id_ = msg.get("id")
    if id_ is None:
        return   # a notification (initialized, cancelled): nothing to answer
    if method == "initialize":
        reply(id_, {"protocolVersion": msg.get("params", {}).get("protocolVersion", "2025-06-18"),
                    "capabilities": {"tools": {}},
                    "serverInfo": {"name": "mistria-playtest", "version": "1"},
                    "instructions": "Plays the Mistria Together test rig game (never the real game). "
                                    "start, then press/mouse/walk_to and look; stop when done."})
    elif method == "ping":
        reply(id_, {})
    elif method == "tools/list":
        reply(id_, {"tools": TOOLS})
    elif method == "tools/call":
        p = msg.get("params", {})
        try:
            reply(id_, {"content": run_tool(p.get("name"), p.get("arguments") or {})})
        except pt.PlayError as e:
            reply(id_, {"content": [text(str(e))], "isError": True})
        except Exception as e:  # report, never die: the session keeps the server
            traceback.print_exc()
            reply(id_, {"content": [text(f"{type(e).__name__}: {e}")], "isError": True})
    else:
        reply(id_, error={"code": -32601, "message": f"no method {method}"})


def main():
    for line in sys.stdin:
        line = line.strip()
        if not line:
            continue
        try:
            msg = json.loads(line)
        except ValueError:
            reply(None, error={"code": -32700, "message": "parse error"})
            continue
        handle(msg)


if __name__ == "__main__":
    main()
