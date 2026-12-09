#!/usr/bin/env python3
"""Play the rig game by hand (or as an AI session): start games that keep
running, press the game's own inputs, look at the screen, read the state.

    tools/playtest.py start [--players 2] [--farm]   boot, and with 2 players connect them
    tools/playtest.py keys                            the input names `key` takes
    tools/playtest.py key p1 Right 30                 hold an input for 30 frames (60 = 1 s)
    tools/playtest.py shot p1 [file.png]              screenshot of that game, prints the path
    tools/playtest.py state p1                        where the player is, time, menus
    tools/playtest.py cmd p1 '{"cmd": "tp", "room": "farm", "x": 800, "y": 800}'
    tools/playtest.py stop

Same isolation as the test rig (tools/rig.sh): its own game copy, saves and
ports. Never run it while `tools/gametest.py` runs, and stop it before one.
See docs/PLAYTEST.md.
"""
import argparse
import json
import os
import signal
import subprocess
import sys
import time
from pathlib import Path

sys.path.insert(0, str(Path(__file__).resolve().parent))
import gametest as gt  # noqa: E402

STATE = gt.RIG / "playtest.json"
SHOTS = gt.RIG / "playtest"
KEYS = ["Up", "Down", "Left", "Right", "Interact", "SecondaryInteract", "UseTool", "UseToolCharged",
        "Journal", "Map", "Back", "ToolbarNext", "ToolbarPrev", "TabRight", "TabLeft", "Jump", "Walk",
        "Ride", "Spell", "Click"]


class _Pid:
    def __init__(self, pid):
        self.pid = pid

    def poll(self):
        try:
            os.kill(self.pid, 0)
            return None
        except OSError:
            return 1


def load():
    if not STATE.exists():
        raise SystemExit("no playtest running: tools/playtest.py start")
    return json.loads(STATE.read_text())


def game(name):
    st = load()
    entry = next((g for g in st["games"] if g["name"] == name), None)
    if entry is None:
        raise SystemExit(f"no game {name}; running: {[g['name'] for g in st['games']]}")
    g = gt.Game(name)
    g.proc = _Pid(entry["pid"])
    g.companion = _Pid(entry["cpid"])
    # Commands are numbered; the game says which one it reads next.
    g.seq = g.state().get("cmd_seq", 0)
    return g


def cmd_start(a):
    if STATE.exists():
        raise SystemExit("a playtest is running: tools/playtest.py stop first")
    import importlib.util
    spec = importlib.util.spec_from_file_location("gtmain", Path(__file__).with_name("gametest.py"))
    gtmain = importlib.util.module_from_spec(spec)
    spec.loader.exec_module(gtmain)
    if gtmain.leftover_companions():
        raise SystemExit("rig companions are running (a test run?); wait for it or tools/rig.sh stop")
    if not gtmain.install(False):
        raise SystemExit("installing the mod into the rig failed")
    names = [f"p{i + 1}" for i in range(a.players)]
    modes = ["new"] + ["title"] * (a.players - 1)
    games = []
    for n, mode in zip(names, modes):
        g = gt.Game(n)
        g.wipe()
        g.start(mode)
        games.append(g)
    STATE.write_text(json.dumps({"games": [{"name": g.name, "pid": g.proc.pid, "cpid": g.companion.pid}
                                           for g in games]}))
    for g, mode in zip(games, modes):
        g.wait(lambda s: s.get("title") if mode == "title" else s.get("in_world"), mode, 120)
    if a.farm or a.players > 1:
        games[0].cmd({"cmd": "tp", "room": gt.FARM_ROOM, "x": gt.FARM_X, "y": gt.FARM_Y})
        gt.wait_arrived(games[0], 30)
    if a.players > 1:
        gt.Session(games, True).connect()
    print("running:", ", ".join(g.name for g in games))


def cmd_stop(a):
    if not STATE.exists():
        print("nothing running")
        return
    for g in load()["games"]:
        for pid in (g["pid"], g["cpid"]):
            try:
                os.killpg(pid, signal.SIGTERM)
            except OSError:
                pass
    time.sleep(2)
    for g in load()["games"]:
        for pid in (g["pid"], g["cpid"]):
            try:
                os.killpg(pid, signal.SIGKILL)
            except OSError:
                pass
    STATE.unlink()
    print("stopped")


def cmd_key(a):
    if a.input not in KEYS:
        raise SystemExit(f"unknown input {a.input}; one of {KEYS}")
    g = game(a.game)
    g.cmd({"cmd": "key", "key": a.input, "frames": a.frames})
    time.sleep(a.frames / 60 + 0.3)   # let it happen before the next look
    print("ok")


def cmd_shot(a):
    g = game(a.game)
    path = Path(a.path) if a.path else SHOTS / f"{a.game}-{time.strftime('%H%M%S')}.png"
    out = gt.game_screenshot(g, path)
    if out is None:
        raise SystemExit("no screenshot (is the game running?)")
    print(out)


def cmd_state(a):
    s = game(a.game).state()
    keep = ["in_world", "title", "room", "x", "y", "paused", "online", "clk", "cal", "gold", "menu"]
    print(json.dumps({k: s[k] for k in keep if k in s}, indent=1))
    if a.all:
        print(json.dumps(s, indent=1)[:4000])


def cmd_cmd(a):
    print(json.dumps(game(a.game).cmd(json.loads(a.json)), indent=1))


def main():
    p = argparse.ArgumentParser(description=__doc__, formatter_class=argparse.RawDescriptionHelpFormatter)
    sub = p.add_subparsers(dest="what", required=True)
    s = sub.add_parser("start")
    s.add_argument("--players", type=int, default=1, choices=[1, 2])
    s.add_argument("--farm", action="store_true", help="put the host on the farm")
    s.set_defaults(fn=cmd_start)
    sub.add_parser("stop").set_defaults(fn=cmd_stop)
    sub.add_parser("keys").set_defaults(fn=lambda a: print(" ".join(KEYS)))
    k = sub.add_parser("key")
    k.add_argument("game")
    k.add_argument("input")
    k.add_argument("frames", type=int, nargs="?", default=2)
    k.set_defaults(fn=cmd_key)
    sh = sub.add_parser("shot")
    sh.add_argument("game")
    sh.add_argument("path", nargs="?")
    sh.set_defaults(fn=cmd_shot)
    st = sub.add_parser("state")
    st.add_argument("game")
    st.add_argument("--all", action="store_true")
    st.set_defaults(fn=cmd_state)
    c = sub.add_parser("cmd")
    c.add_argument("game")
    c.add_argument("json")
    c.set_defaults(fn=cmd_cmd)
    a = p.parse_args()
    a.fn(a)


if __name__ == "__main__":
    main()
