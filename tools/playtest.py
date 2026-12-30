#!/usr/bin/env python3
"""Play the rig game by hand (or as an AI session): start games that keep
running, press the game's own inputs, move and click its mouse, walk to a
spot, look at one or both screens, read the state.

    tools/playtest.py start [--players 2] [--farm]   boot, and with 2 players connect them
    tools/playtest.py keys                            the input names `press` takes
    tools/playtest.py press p1 "Right*30 Interact"   inputs in turn; Up+Right*20 holds both
    tools/playtest.py mouse p1 820 760 [--click left] move the cursor to a room position
    tools/playtest.py walk p1 900 700                 walk there with the arrow inputs
    tools/playtest.py look p1 [p2]                    screenshot (both side by side), prints the path
    tools/playtest.py clip p1 [--seconds 2]           frames over time in one picture
    tools/playtest.py state p1                        where the player is, time, cursor
    tools/playtest.py wait p1 --until 9:00            wait for the game clock (or --seconds)
    tools/playtest.py cmd p1 '{"cmd": "tp", "room": "farm", "x": 800, "y": 800}'
    tools/playtest.py stop

`tools/playtest_mcp.py` serves the same as MCP tools (`.mcp.json`).

Same isolation as the test rig (tools/rig.sh): its own game copy, saves and
ports. Never run it while `tools/gametest.py` runs, and stop it before one.
See docs/PLAYTEST.md.
"""
import argparse
import ctypes
import json
import math
import os
import re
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
        "Ride", "Spell", "Click", "PickUpOne", "Throw", "RotateLeft", "RotateRight"] + \
       [f"Slot{i}" for i in range(10)]


class PlayError(Exception):
    pass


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
        raise PlayError("no playtest running: start one first")
    return json.loads(STATE.read_text())


def running():
    return [g["name"] for g in load()["games"]] if STATE.exists() else []


def game(name):
    st = load()
    entry = next((g for g in st["games"] if g["name"] == name), None)
    if entry is None:
        raise PlayError(f"no game {name}; running: {[g['name'] for g in st['games']]}")
    g = gt.Game(name)
    g.proc = _Pid(entry["pid"])
    g.companion = _Pid(entry["cpid"])
    if g.proc.poll() is not None:
        raise PlayError(f"{name} is not running any more (crashed or killed); stop and start again")
    # Commands are numbered. The game says which one it reads next, but only
    # every 15 frames: a call right after another would reuse a number, so
    # also count the command files already written (start wipes them).
    seq = g.state().get("cmd_seq", 0)
    for f in g.ipc.glob("dev_*_*.json"):
        n = f.stem.rsplit("_", 1)[-1]
        if n.isdigit():
            seq = max(seq, int(n) + 1)
    g.seq = seq
    return g


def call(g, command, timeout=20):
    try:
        return g.cmd(command, timeout)
    except gt.Failure as e:
        raise PlayError(str(e)) from None


# --- start / stop -----------------------------------------------------------

def start(players=1, farm=False):
    if STATE.exists():
        raise PlayError("a playtest is running: stop it first")
    import importlib.util
    spec = importlib.util.spec_from_file_location("gtmain", Path(__file__).with_name("gametest.py"))
    gtmain = importlib.util.module_from_spec(spec)
    spec.loader.exec_module(gtmain)
    if gtmain.leftover_companions():
        raise PlayError("rig companions are running (a test run?); wait for it, or tools/rig.sh stop "
                        "if nothing else uses the rig")
    if not gtmain.install(False):
        raise PlayError("installing the mod into the rig failed")
    names = [f"p{i + 1}" for i in range(players)]
    modes = ["new"] + ["title"] * (players - 1)
    games = []
    for n, mode in zip(names, modes):
        g = gt.Game(n)
        g.wipe()
        g.start(mode)
        games.append(g)
    STATE.write_text(json.dumps({"games": [{"name": g.name, "pid": g.proc.pid, "cpid": g.companion.pid}
                                           for g in games]}))
    try:
        for g, mode in zip(games, modes):
            g.wait(lambda s: s.get("title") if mode == "title" else s.get("in_world"), mode, 120)
        if farm or players > 1:
            games[0].cmd({"cmd": "tp", "room": gt.FARM_ROOM, "x": gt.FARM_X, "y": gt.FARM_Y})
            gt.wait_arrived(games[0], 30)
        if players > 1:
            gt.Session(games, True).connect()
    except gt.Failure as e:
        stop()
        raise PlayError(f"start failed: {e}") from None
    return "running: " + ", ".join(g.name for g in games) + \
        (" (p1 hosts, p2 joined as a farmhand)" if players > 1 else "")


def stop():
    if not STATE.exists():
        return "nothing running"
    games = load()["games"]
    for sig in (signal.SIGTERM, signal.SIGKILL):
        for g in games:
            for pid in (g["pid"], g["cpid"]):
                try:
                    os.killpg(pid, sig)
                except OSError:
                    pass
        if sig == signal.SIGTERM:
            time.sleep(2)
    STATE.unlink()
    return "stopped"


# --- inputs -----------------------------------------------------------------

STEP = re.compile(r"^([A-Za-z0-9+]+)(?:\*(\d+))?$")


def parse_steps(text):
    """"Right*30 Interact Up+Left*10 wait*20" -> [(["Right"], 30), ...];
    `wait` presses nothing for that many frames."""
    steps = []
    for tok in text.replace(",", " ").split():
        m = STEP.match(tok)
        if not m:
            raise PlayError(f"bad step {tok!r}: write Input, Input*frames or A+B*frames")
        names = m.group(1).split("+")
        frames = int(m.group(2) or 2)
        for n in names:
            if n != "wait" and n not in KEYS:
                raise PlayError(f"unknown input {n}; one of: {' '.join(KEYS)}")
        if "wait" in names and len(names) > 1:
            raise PlayError("wait cannot be combined")
        steps.append((names, frames))
    if not steps:
        raise PlayError("no inputs given")
    return steps


def press(name, text):
    g = game(name)
    for names, frames in parse_steps(text):
        if names != ["wait"]:
            call(g, {"cmd": "key", "keys": names, "frames": frames})
        # The game reads commands every 6 frames; give it the hold time and
        # a little more before the next step.
        time.sleep(frames / 60 + 0.15)
    return "ok"


# --- the mouse: the game's own X server (each rig game has one) --------------

_X = {}


def _xlib():
    if not _X:
        x11 = ctypes.CDLL("libX11.so.6")
        xt = ctypes.CDLL("libXtst.so.6")
        x11.XOpenDisplay.restype = ctypes.c_void_p
        x11.XOpenDisplay.argtypes = [ctypes.c_char_p]
        x11.XCloseDisplay.argtypes = [ctypes.c_void_p]
        x11.XFlush.argtypes = [ctypes.c_void_p]
        x11.XDisplayWidth.argtypes = [ctypes.c_void_p, ctypes.c_int]
        x11.XDisplayHeight.argtypes = [ctypes.c_void_p, ctypes.c_int]
        xt.XTestFakeMotionEvent.argtypes = [ctypes.c_void_p, ctypes.c_int, ctypes.c_int, ctypes.c_int,
                                            ctypes.c_ulong]
        xt.XTestFakeButtonEvent.argtypes = [ctypes.c_void_p, ctypes.c_uint, ctypes.c_int, ctypes.c_ulong]
        x11.XStringToKeysym.restype = ctypes.c_ulong
        x11.XStringToKeysym.argtypes = [ctypes.c_char_p]
        x11.XKeysymToKeycode.restype = ctypes.c_ubyte
        x11.XKeysymToKeycode.argtypes = [ctypes.c_void_p, ctypes.c_ulong]
        xt.XTestFakeKeyEvent.argtypes = [ctypes.c_void_p, ctypes.c_uint, ctypes.c_int, ctypes.c_ulong]
        _X.update(x11=x11, xt=xt)
    return _X["x11"], _X["xt"]


class XDisplay:
    """The X server inside one rig game's gamescope. Never the desktop's: the
    name is read from the game binary's own environment and checked."""

    def __init__(self, g):
        name = gt.game_env(g, "DISPLAY", game_only=True)
        if not name:
            raise PlayError(f"{g.name}: cannot find the game's X display")
        if name == os.environ.get("DISPLAY"):
            raise PlayError(f"{g.name}: the game's display {name} is this desktop's; refusing")
        self.x11, self.xt = _xlib()
        self.d = self.x11.XOpenDisplay(name.encode())
        if not self.d:
            raise PlayError(f"{g.name}: cannot open X display {name}")
        self.w = self.x11.XDisplayWidth(self.d, 0)
        self.h = self.x11.XDisplayHeight(self.d, 0)
        if self.w > 1920 or self.h > 1080:
            self.close()
            raise PlayError(f"{g.name}: display {name} is {self.w}x{self.h}, not a rig game's; refusing")

    def move(self, sx, sy):
        self.xt.XTestFakeMotionEvent(self.d, -1, int(sx), int(sy), 0)
        self.x11.XFlush(self.d)

    def button(self, n, down):
        self.xt.XTestFakeButtonEvent(self.d, n, 1 if down else 0, 0)
        self.x11.XFlush(self.d)

    def key(self, name, hold=0.06):
        """Press a real key by its X name: a, 1, Return, BackSpace, Escape."""
        code = self.x11.XKeysymToKeycode(self.d, self.x11.XStringToKeysym(name.encode()))
        if not code:
            raise PlayError(f"no key {name}")
        for down in (1, 0):
            self.xt.XTestFakeKeyEvent(self.d, code, down, 0)
            self.x11.XFlush(self.d)
            time.sleep(hold)

    def close(self):
        if self.d:
            self.x11.XCloseDisplay(self.d)
            self.d = None


BUTTONS = {"left": 1, "middle": 2, "right": 3}


def fresh_state(g, after_frame=None, timeout=3):
    """The state, written after `after_frame` (it is written every 15 frames)."""
    s = g.state()
    if after_frame is None:
        after_frame = s.get("frame", 0)
    deadline = time.time() + timeout
    while s.get("frame", 0) <= after_frame and time.time() < deadline:
        time.sleep(0.05)
        s = g.state()
    return s


def _pointer(xd, sx, sy):
    # A small move first: the game notices the mouse only when it moves.
    xd.move(sx + 1, sy)
    time.sleep(0.05)
    xd.move(sx, sy)
    time.sleep(0.1)


def steady_camera(g, timeout=3):
    s = fresh_state(g)
    deadline = time.time() + timeout
    while time.time() < deadline:
        s2 = fresh_state(g, s.get("frame", 0))
        a, b = s.get("cam"), s2.get("cam")
        if a is None or b is None or all(abs(i - j) < 0.5 for i, j in zip(a, b)):
            return s2
        s = s2
    return s


def mouse(name, x, y, space="room", click=None, hold_frames=4):
    """Put the cursor on a room position (what `state` reports for players
    and objects) or a screen pixel, optionally click there."""
    if click is not None and click not in BUTTONS:
        raise PlayError(f"click is one of {list(BUTTONS)}")
    g = game(name)
    xd = XDisplay(g)
    aimed = None
    try:
        if space == "room":
            # The camera eases after the player: aim once it is still, then
            # check where the game's cursor landed and correct.
            s = steady_camera(g)
            for _ in range(3):
                cam = s.get("cam")
                if not s.get("in_world") or not cam:
                    raise PlayError(f"{name} is not in the world; use space=screen")
                sx = (x - cam[0]) * xd.w / (cam[2] - cam[0])
                sy = (y - cam[1]) * xd.h / (cam[3] - cam[1])
                if not (0 <= sx < xd.w and 0 <= sy < xd.h):
                    raise PlayError(f"room position {x},{y} is off screen (camera {cam}); walk closer")
                _pointer(xd, sx, sy)
                s = fresh_state(g)
                m = s.get("mouse")
                aimed = [round(v, 1) for v in m] if m else None
                if m and abs(m[0] - x) <= 2 and abs(m[1] - y) <= 2:
                    break
        elif space == "screen":
            sx, sy = x, y
            _pointer(xd, sx, sy)
        else:
            raise PlayError("space is room or screen")
        if click:
            xd.button(BUTTONS[click], True)
            time.sleep(max(1, hold_frames) / 60)
            xd.button(BUTTONS[click], False)
            time.sleep(0.2)
    finally:
        xd.close()
    s = fresh_state(g)
    out = {"screen": [round(sx), round(sy)], "clicked": click}
    if aimed is not None:
        out["cursor_at_click" if click else "cursor"] = aimed
    if click:
        # The camera follows the player, so the cursor's room position moves
        # when the player does.
        out["cursor_now"] = [round(v, 1) for v in s["mouse"]] if s.get("mouse") else None
    return out


# --- walking ----------------------------------------------------------------

def walk_to(name, x, y, tolerance=6, timeout=40):
    """Walk with the arrow inputs until within `tolerance` pixels. Steers on
    the reported position; side-steps when blocked. Stops on a room change."""
    g = game(name)
    s = fresh_state(g)
    if not s.get("in_world"):
        raise PlayError(f"{name} is not in the world")
    room = s.get("loc")
    start_xy = [round(s["x"]), round(s["y"])]
    best = math.hypot(x - s["x"], y - s["y"])
    stuck = 0
    side = 0
    deadline = time.time() + timeout
    while True:
        dx, dy = x - s["x"], y - s["y"]
        dist = math.hypot(dx, dy)
        at = [round(s["x"]), round(s["y"])]
        if dist <= tolerance:
            return {"arrived": True, "at": at, "from": start_xy}
        if s.get("loc") != room:
            return {"arrived": False, "why": f"room changed to {s.get('loc')}", "at": at}
        if time.time() > deadline:
            return {"arrived": False, "why": "timeout", "at": at, "left": round(dist)}
        if s.get("paused"):
            return {"arrived": False, "why": "the game is paused (a menu or scene is open)", "at": at}
        keys = []
        if abs(dx) > tolerance / 2:
            keys.append("Right" if dx > 0 else "Left")
        if abs(dy) > tolerance / 2:
            keys.append("Down" if dy > 0 else "Up")
        if stuck >= 2:
            # Blocked: step sideways to the way we want to go, then retry.
            side += 1
            if side > 6:
                return {"arrived": False, "why": "blocked", "at": at, "left": round(dist)}
            if abs(dx) >= abs(dy):
                keys = ["Down" if side % 2 else "Up"]
            else:
                keys = ["Right" if side % 2 else "Left"]
            frames = 12 * ((side + 1) // 2)
            stuck = 0
        else:
            # Hold for most of the way at walking speed, then re-aim.
            frames = int(max(4, min(30, dist / 1.6 * 0.8)))
        frame0 = s.get("frame", 0)
        call(g, {"cmd": "key", "keys": keys, "frames": frames})
        time.sleep(frames / 60)
        s = fresh_state(g, frame0 + frames // 2)
        now = math.hypot(x - s["x"], y - s["y"])
        if now < best - 2:
            best = now
            stuck = 0
        else:
            stuck += 1


# --- looking ----------------------------------------------------------------

def _shot(g, path):
    out = gt.game_screenshot(g, path)
    if out is None:
        raise PlayError(f"no screenshot from {g.name}")
    return out


def look(names, path=None):
    """One game's screen, or several side by side (left to right as named)."""
    SHOTS.mkdir(parents=True, exist_ok=True)
    stamp = time.strftime("%H%M%S")
    shots = []
    for n in names:
        g = game(n)
        shots.append(_mark_cursor(g, _shot(g, SHOTS / f"{n}-{stamp}.png")))
    if len(shots) == 1:
        if path:
            Path(path).write_bytes(shots[0].read_bytes())
            return Path(path)
        return shots[0]
    out = Path(path) if path else SHOTS / f"{'+'.join(names)}-{stamp}.png"
    _magick([*map(str, shots), "-background", "black", "-splice", "4x0", "+append", "-chop", "4x0", "+repage",
             str(out)])
    return out


def _mark_cursor(g, path):
    """The game's cursor is not in the screenshot: once the mouse was used,
    draw a ring where it points."""
    s = g.state()
    gui, cam = s.get("mouse_gui"), s.get("cam")
    if not (s.get("using_mouse") and gui and cam):
        return path
    scale = 960 / max(1, cam[2] - cam[0])
    x, y = gui[0] * scale, gui[1] * scale
    _magick([str(path), "-fill", "none", "-stroke", "#ff2020", "-strokewidth", "2",
             "-draw", f"circle {x:.0f},{y:.0f} {x + 7:.0f},{y:.0f}",
             "-draw", f"point {x:.0f},{y:.0f}", str(path)])
    return path


def clip(name, seconds=2.0, frames=6, path=None):
    """`frames` screenshots over `seconds`, in one picture (rows of 3, half
    size, read left to right then down)."""
    g = game(name)
    SHOTS.mkdir(parents=True, exist_ok=True)
    stamp = time.strftime("%H%M%S")
    frames = max(2, min(12, frames))
    gap = seconds / (frames - 1)
    shots = []
    t0 = time.time()
    for i in range(frames):
        wait_s = t0 + i * gap - time.time()
        if wait_s > 0:
            time.sleep(wait_s)
        shots.append(str(_shot(g, SHOTS / f"{name}-{stamp}-clip{i}.png")))
    _mark_cursor(g, shots[-1])
    rows = []
    for r in range(0, len(shots), 3):
        row = SHOTS / f"{name}-{stamp}-row{r}.png"
        _magick([*shots[r:r + 3], "-resize", "50%", "-background", "black", "-splice", "2x2",
                 "+append", str(row)])
        rows.append(str(row))
    out = Path(path) if path else SHOTS / f"{name}-{stamp}-clip.png"
    _magick([*rows, "-append", str(out)])
    for f in shots + rows:
        Path(f).unlink(missing_ok=True)
    return out


def _magick(args):
    r = subprocess.run(["magick", *args], capture_output=True, text=True, timeout=30)
    if r.returncode != 0:
        raise PlayError(f"magick failed: {r.stderr.strip()[:300]}")


# --- state and time ---------------------------------------------------------

def clock_text(secs):
    if secs is None:
        return None
    h, m = divmod(int(secs) // 60, 60)
    return f"{h % 24}:{m:02d}" + (" (+1 day)" if h >= 24 else "")


def summary(name):
    s = game(name).state()
    if s.get("title"):
        return {"game": name, "screen": "title", "online": s.get("online", False)}
    out = {"game": name, "in_world": s.get("in_world"), "online": s.get("online"),
           "host": s.get("self_id") == s.get("host_id") if s.get("online") else None}
    if s.get("in_world"):
        room = s.get("room_name") or ""
        out.update(room=(room[3:] if room.startswith("rm_") else room) or s.get("loc"), x=round(s["x"]), y=round(s["y"]), time=clock_text(s.get("clk")),
                   calendar=s.get("cal"), paused=s.get("paused"), traveling=s.get("traveling"),
                   cursor=[round(v) for v in s["mouse"]] if s.get("mouse") else None,
                   camera=[round(v) for v in s["cam"]] if s.get("cam") else None)
    out["others"] = [{"name": p.get("name"),
                      "room": out.get("room") if p.get("loc") == s.get("loc") else p.get("loc"),
                      "at": [round(p["ghost"]["x"]), round(p["ghost"]["y"])] if p.get("ghost") else None}
                     for p in s.get("peers", [])]
    return out


def wait(name, seconds=None, until=None, timeout=300):
    """Wait real seconds, or until the game clock reads `until` ("9:00")."""
    g = game(name)
    if until is None:
        time.sleep(min(float(seconds or 1), timeout))
        return summary(name)
    m = re.match(r"^(\d{1,2}):(\d{2})$", until.strip())
    if not m:
        raise PlayError("until is H:MM, e.g. 9:00")
    target = int(m.group(1)) * 3600 + int(m.group(2)) * 60
    deadline = time.time() + timeout
    while time.time() < deadline:
        clk = g.state().get("clk")
        if clk is not None and clk >= target:
            return summary(name)
        time.sleep(1)
    raise PlayError(f"the clock did not reach {until} in {timeout}s (now {clock_text(g.state().get('clk'))});"
                    ' move it with the dev command {"cmd": "clock", "set": SECONDS}')


def dev(name, command):
    return call(game(name), command)


# --- command line -------------------------------------------------------------

def main():
    p = argparse.ArgumentParser(description=__doc__, formatter_class=argparse.RawDescriptionHelpFormatter)
    sub = p.add_subparsers(dest="what", required=True)
    s = sub.add_parser("start")
    s.add_argument("--players", type=int, default=1, choices=[1, 2])
    s.add_argument("--farm", action="store_true", help="put the host on the farm")
    s.set_defaults(fn=lambda a: start(a.players, a.farm))
    sub.add_parser("stop").set_defaults(fn=lambda a: stop())
    sub.add_parser("keys").set_defaults(fn=lambda a: " ".join(KEYS))
    k = sub.add_parser("press")
    k.add_argument("game")
    k.add_argument("steps", help='e.g. "Right*30 Interact Up+Left*10 wait*20"')
    k.set_defaults(fn=lambda a: press(a.game, a.steps))
    # Old form: key GAME INPUT [FRAMES].
    k = sub.add_parser("key")
    k.add_argument("game")
    k.add_argument("input")
    k.add_argument("frames", type=int, nargs="?", default=2)
    k.set_defaults(fn=lambda a: press(a.game, f"{a.input}*{a.frames}"))
    m = sub.add_parser("mouse")
    m.add_argument("game")
    m.add_argument("x", type=float)
    m.add_argument("y", type=float)
    m.add_argument("--screen", action="store_true", help="x y are screen pixels, not a room position")
    m.add_argument("--click", choices=list(BUTTONS))
    m.set_defaults(fn=lambda a: mouse(a.game, a.x, a.y, "screen" if a.screen else "room", a.click))
    w = sub.add_parser("walk")
    w.add_argument("game")
    w.add_argument("x", type=float)
    w.add_argument("y", type=float)
    w.set_defaults(fn=lambda a: walk_to(a.game, a.x, a.y))
    lk = sub.add_parser("look", aliases=["shot"])
    lk.add_argument("games", nargs="+")
    lk.add_argument("--out")
    lk.set_defaults(fn=lambda a: look(a.games, a.out))
    c = sub.add_parser("clip")
    c.add_argument("game")
    c.add_argument("--seconds", type=float, default=2.0)
    c.add_argument("--frames", type=int, default=6)
    c.set_defaults(fn=lambda a: clip(a.game, a.seconds, a.frames))
    st = sub.add_parser("state")
    st.add_argument("game")
    st.add_argument("--all", action="store_true")
    st.set_defaults(fn=lambda a: game(a.game).state() if a.all else summary(a.game))
    wt = sub.add_parser("wait")
    wt.add_argument("game")
    wt.add_argument("--seconds", type=float)
    wt.add_argument("--until")
    wt.set_defaults(fn=lambda a: wait(a.game, a.seconds, a.until))
    cc = sub.add_parser("cmd")
    cc.add_argument("game")
    cc.add_argument("json")
    cc.set_defaults(fn=lambda a: dev(a.game, json.loads(a.json)))
    a = p.parse_args()
    try:
        out = a.fn(a)
    except PlayError as e:
        raise SystemExit(str(e)) from None
    print(out if isinstance(out, (str, Path)) else json.dumps(out, indent=1))


if __name__ == "__main__":
    main()
