"""Helpers for the automated game test suite (stdlib only).

Scenarios drive real game instances in the isolated rig (tools/rig.sh) through
the dev command channel of MtDev.gml. See AGENTS.md, "The test rig and scenarios".
"""
import json
import os
import shutil
import signal
import subprocess
import time
from concurrent.futures import ThreadPoolExecutor
from pathlib import Path

REPO = Path(__file__).resolve().parent.parent.parent
RIG = Path(os.environ.get("MT_RIG") or
           f"{os.environ.get('XDG_STATE_HOME') or (os.environ['HOME'] + '/.local/state')}/mistria-together-rig")
COMPANION = REPO / "target" / "release" / "mistria-together"
RIG_SH = REPO / "tools" / "rig.sh"
FARM_ROOM, FARM_X, FARM_Y = "farm", 800, 800
# Parallel runs (`gametest.py run --jobs N`) start one process per scenario with
# MT_WORKER=1..N. Each worker has its own instance names (w1p1, ...), game port
# and LAN beacon port, so workers never see each other. Worker 0 is a plain
# sequential run with the old names (p1, ...).
WORKER = int(os.environ.get("MT_WORKER") or 0)
PREFIX = f"w{WORKER}" if WORKER else ""
# The rig hosts on its own port so a real companion on 7777 does not get in the way.
RIG_PORT = str(17777 + 10 * WORKER)
BEACON_PORT = str(27778 + WORKER)
# Inherited by every game and companion this process starts (restart_companion too).
os.environ["MISTRIA_TOGETHER_DEFAULT_PORT"] = RIG_PORT
os.environ["MISTRIA_TOGETHER_BEACON_PORT"] = BEACON_PORT
# Never the player's own Steam account.
os.environ["MISTRIA_TOGETHER_STEAM"] = "off"
# Bug reports (W2) go to the rig, never to the real desktop.
os.environ["MISTRIA_TOGETHER_REPORT_DIR"] = str(RIG / f"reports{WORKER}")
# A reused game grows by some hundred MB; past this (resident plus swapped, in
# MB) it is replaced instead.
MAX_GAME_MB = int(os.environ.get("MT_RIG_MAX_MB") or 3300)


# The game's own speed, and the one for everyday runs: it counts in frames, so a night
# takes 6 s instead of 15. The clocks of the companion and the network stay as they are.
FPS, FAST_FPS, RUSH_FPS = 60, 240, 360
# How often a waiting scenario looks: for the answer to a command, and at the game's state
# (which the game writes every sixth frame).
POLL, LOOK = 0.004, 0.03


# Memory (GB) that a run leaves to everything else on the computer, and what two games take.
SPARE_GB, PAIR_GB = 10, 5.5


def disk_gb():
    """Disk space that is free for the rig: a full disk breaks the games in odd ways."""
    return shutil.disk_usage(RIG).free / 2**30


def free_gb():
    """Memory that is free or can be freed at once."""
    with open("/proc/meminfo") as f:
        return next(int(line.split()[1]) for line in f if line.startswith("MemAvailable:")) / 2**20


class Failure(AssertionError):
    pass


class Skip(Exception):
    """A scenario that could not test anything: reported as SKIP, not PASS."""


_report = {"passed": 0, "failed": 0}


def expect(condition, message):
    if condition:
        _report["passed"] += 1
        print(f"    ok    {message}")
    else:
        _report["failed"] += 1
        print(f"    FAIL  {message}")
        raise Failure(message)


def expect_equal(a, b, message):
    expect(a == b, f"{message} ({a!r} == {b!r})" if a == b else f"{message}: {a!r} != {b!r}")


def digest_diff(a, b, limit=10):
    sa, sb = set(a), set(b)
    return {"only_first": sorted(sa - sb)[:limit], "only_second": sorted(sb - sa)[:limit]}


def expect_same_world(games, where="near", radius=14, timeout=5.0):
    """All games agree on the world digest within `timeout` seconds."""
    deadline = time.time() + timeout
    while True:
        digests = [d["lines"] for d in cmd_all(games, {"cmd": "digest", "scope": where, "radius": radius})]
        if all(d == digests[0] for d in digests[1:]):
            expect(True, f"same world ({where}, {len(digests[0])} entries) on {[g.name for g in games]}")
            return
        if time.time() >= deadline:
            for g, d in zip(games[1:], digests[1:]):
                print(f"    diff {games[0].name} vs {g.name}: {digest_diff(digests[0], d)}")
            expect(False, f"same world ({where})")
        time.sleep(0.15)


def screenshot(game, path):
    """Best effort; never fails a scenario. With several rig games running the
    gamescope sockets cannot be told apart: one picture per live socket is
    written as <path stem>-<socket>.png. Returns the files written."""
    import glob
    path = Path(path)
    path.parent.mkdir(parents=True, exist_ok=True)
    out = []
    for sock in sorted(glob.glob(f"/run/user/{os.getuid()}/gamescope-[0-9]*")):
        if sock.endswith((".lock", "-ei")):
            continue
        dest = path.with_name(f"{path.stem}-{os.path.basename(sock)}.png")
        try:
            subprocess.run(["gamescopectl", "screenshot", str(dest)], timeout=5, capture_output=True,
                           env=dict(os.environ, GAMESCOPE_WAYLAND_DISPLAY=os.path.basename(sock)))
            for _ in range(20):
                if dest.exists():
                    out.append(dest)
                    break
                time.sleep(0.1)
        except Exception:
            pass
    return out


def game_display(game):
    """The gamescope display a rig game draws on, read from the environment of
    a process under its `rig.sh run` (gamescope gives it to the game)."""
    return game_env(game, "GAMESCOPE_WAYLAND_DISPLAY")


def game_env(game, name, game_only=False):
    """An environment variable of a process under this rig game's gamescope
    (`DISPLAY` is its own X server, `GAMESCOPE_WAYLAND_DISPLAY` its screen).
    `game_only`: read it only from the game binary itself, never from the
    launcher above gamescope (whose `DISPLAY` is the desktop's)."""
    if game.proc is None:
        return None
    todo = [game.proc.pid]
    seen = set()
    while todo:
        pid = todo.pop()
        if pid in seen:
            continue
        seen.add(pid)
        try:
            env = Path(f"/proc/{pid}/environ").read_bytes().split(b"\0")
            exe = Path(f"/proc/{pid}/cmdline").read_bytes().split(b"\0")[0]
        except OSError:
            continue
        key = name.encode() + b"="
        if game_only and not exe.endswith(b"FieldsOfMistria"):
            env = []
        for kv in env:
            if kv.startswith(key):
                return kv.split(b"=", 1)[1].decode()
        # gamescope starts its children from other threads: every task's list.
        for task in Path(f"/proc/{pid}/task").glob("*"):
            try:
                todo.extend(int(k) for k in (task / "children").read_text().split())
            except OSError:
                pass
    return None


def game_screenshot(game, path):
    """A picture of this one game's screen, or None."""
    disp = game_display(game)
    if disp is None:
        return None
    path = Path(path)
    path.parent.mkdir(parents=True, exist_ok=True)
    path.unlink(missing_ok=True)
    subprocess.run(["gamescopectl", "screenshot", str(path)], timeout=5, capture_output=True,
                   env=dict(os.environ, GAMESCOPE_WAYLAND_DISPLAY=disp))
    for _ in range(30):
        if path.exists() and path.stat().st_size > 0:
            return path
        time.sleep(0.1)
    return None


class Game:
    def __init__(self, name):
        self.name = name
        self.data = RIG / name / "FieldsOfMistria"
        self.ipc = self.data / "mod_data" / "mistria_together" / "ipc"
        self.seq = 0
        self.proc = None
        self.companion = None
        self.customize = False
        self.fps = FPS
        self.log_offset = 0
        self.out = RIG / f"{name}.out"
        self.companion_out = RIG / f"{name}.companion.out"

    # -- process control -------------------------------------------------
    def wipe(self):
        shutil.rmtree(self.data / "mod_data", ignore_errors=True)
        shutil.rmtree(self.data / "saves", ignore_errors=True)
        self.seq = 0

    @property
    def number(self):
        """1 for p1 / w3p1, 2 for p2 / w3p2, ..."""
        tail = self.name.rsplit("p", 1)[-1]
        return int(tail) if tail.isdigit() else 0

    def start(self, mode="new", dev_name=None, customize=False, size=None, fps=None):
        # A new farmhand gets the character-creation screen only in scenarios
        # that ask for it (CUSTOMIZE = True); everywhere else it costs time.
        self.customize = customize
        self.fps = fps or self.fps
        # Something else may have filled the memory since the run began.
        deadline = time.time() + 60
        while free_gb() < SPARE_GB / 2:
            if time.time() > deadline:
                raise Failure(f"only {free_gb():.0f} GB of memory free: no other game is started")
            time.sleep(1)
        self.log_offset = 0
        env = dict(os.environ, MT_RIG=str(RIG), MISTRIA_TOGETHER_DEV=mode,
                   MISTRIA_TOGETHER_DEFAULT_PORT=RIG_PORT,
                   MISTRIA_TOGETHER_BEACON_PORT=BEACON_PORT,
                   MISTRIA_TOGETHER_DEV_CUSTOMIZE="1" if customize else "0",
                   MISTRIA_TOGETHER_DEV_NAME=dev_name or f"P{self.number}")
        if size:
            env["MT_RIG_SIZE"] = size
        env["MT_RIG_FPS"] = str(self.fps)
        env["MISTRIA_TOGETHER_DEV_LOOK"] = str(self.number)
        self._start_companion("wb")
        self.proc = subprocess.Popen(
            ["nice", "-n", "10", str(RIG_SH), "run", self.name], env=env,
            stdout=open(self.out, "wb"), stderr=subprocess.STDOUT, start_new_session=True)

    def stop(self):
        for p in (self.proc, self.companion):
            if p is not None and p.poll() is None:
                try:
                    os.killpg(p.pid, signal.SIGTERM)
                except ProcessLookupError:
                    pass
        for p in (self.proc, self.companion):
            if p is not None:
                try:
                    p.wait(timeout=10)
                except subprocess.TimeoutExpired:
                    try:
                        os.killpg(p.pid, signal.SIGKILL)
                    except ProcessLookupError:
                        pass

    def alive(self):
        return (self.proc is not None and self.proc.poll() is None
                and self.companion is not None and self.companion.poll() is None)

    def reset(self, mode, timeout=60):
        """Make a running game look freshly booted (about 3 s instead of 20):
        back to the title, a new companion, no saves or mod data, mod state
        cleared. Raises Failure if the game will not come back."""
        # The game can ignore the request (during a morning's wake-up, say):
        # ask again until it is at the title.
        deadline = time.time() + 30
        asked = 0
        while True:
            st = self.state()
            if st.get("title"):
                break
            if time.time() >= deadline:
                raise Failure(f"{self.name}: did not return to the title")
            if st.get("in_world") and time.time() - asked > 4:
                self.cmd({"cmd": "quit_to_title"})
                asked = time.time()
            time.sleep(LOOK)
        os.killpg(self.companion.pid, signal.SIGTERM)
        self.companion.wait(timeout=10)
        shutil.rmtree(self.data / "saves", ignore_errors=True)
        (self.data / "saves").mkdir(parents=True, exist_ok=True)
        mod_data = self.data / "mod_data"
        ipc_parent = self.ipc.parent
        for entry in mod_data.iterdir():
            if entry != ipc_parent:
                shutil.rmtree(entry, ignore_errors=True) if entry.is_dir() else entry.unlink(missing_ok=True)
        for entry in ipc_parent.iterdir():
            if entry != self.ipc:
                shutil.rmtree(entry, ignore_errors=True) if entry.is_dir() else entry.unlink(missing_ok=True)
        for entry in self.ipc.iterdir():
            entry.unlink(missing_ok=True)
        self.log_offset = self.out.stat().st_size
        self._start_companion("wb")
        self.cmd({"cmd": "reset", "mode": mode})
        (self.ipc / "dev_state.json").unlink(missing_ok=True)
        if mode == "title":
            # The reset ends with a delayed "off" to the new companion. A
            # scenario that joins before it has run would be cancelled by it.
            self.wait(lambda s: s.get("title") and not s.get("waking"), "the reset to finish", 20)

    def _start_companion(self, how):
        # XDG_DATA_HOME: the companion keeps its log there. Without it every rig
        # companion shared (and rotated) the log in the user's real home.
        env = dict(os.environ, MISTRIA_TOGETHER_DEFAULT_PORT=RIG_PORT,
                   MISTRIA_TOGETHER_BEACON_PORT=BEACON_PORT,
                   XDG_DATA_HOME=str(RIG / self.name))
        self.companion = subprocess.Popen(
            [str(COMPANION), "daemon", "--data-dir", str(self.data)], env=env,
            stdout=open(self.companion_out, how), stderr=subprocess.STDOUT, start_new_session=True)

    def memory_mb(self):
        """Resident plus swapped memory of this instance's game, or 0."""
        want = f"XDG_DATA_HOME={RIG / self.name}".encode()
        for proc in Path("/proc").glob("[0-9]*"):
            try:
                if (proc / "comm").read_text().strip() != "FieldsOfMistria":
                    continue
                if want not in (proc / "environ").read_bytes().split(b"\0"):
                    continue
                status = (proc / "status").read_text().splitlines()
                return sum(int(l.split()[1]) for l in status
                           if l.startswith(("VmRSS:", "VmSwap:"))) // 1024
            except OSError:
                continue
        return 0

    def kill(self):
        """Kill the game and its companion at once, no clean quit (a crash or
        a pulled plug). The scenario's cleanup then finds them gone."""
        for p in (self.proc, self.companion):
            if p is not None and p.poll() is None:
                try:
                    os.killpg(p.pid, signal.SIGKILL)
                except ProcessLookupError:
                    pass
        for p in (self.proc, self.companion):
            if p is not None:
                try:
                    p.wait(timeout=10)
                except subprocess.TimeoutExpired:
                    pass

    def save_files(self):
        """{name: sha256} of this instance's save files."""
        out = {}
        saves = self.data / "saves"
        if saves.exists():
            for f in sorted(saves.rglob("*")):
                if f.is_file():
                    out[str(f.relative_to(saves))] = sha256(f)
        return out

    def stop_companion(self):
        if self.companion is not None and self.companion.poll() is None:
            os.killpg(self.companion.pid, signal.SIGTERM)
            self.companion.wait(timeout=10)

    def restart_companion(self):
        self.stop_companion()
        self._start_companion("ab")

    # -- observation -----------------------------------------------------
    def state(self):
        path = self.ipc / "dev_state.json"
        for _ in range(17):
            try:
                return json.loads(path.read_text())
            except (OSError, ValueError):
                time.sleep(LOOK)
        return {}

    def wait(self, predicate, what, timeout=20):
        deadline = time.time() + timeout
        while time.time() < deadline:
            if self.proc is not None and self.proc.poll() is not None:
                raise Failure(f"{self.name} exited while waiting for {what}")
            st = self.state()
            if predicate(st):
                return st
            time.sleep(LOOK)
        raise Failure(f"{self.name}: timed out after {timeout}s waiting for {what}")

    def log(self):
        """The game's output since the current scenario started."""
        try:
            with open(self.out, "rb") as f:
                f.seek(self.log_offset)
                return f.read().decode(errors="replace")
        except OSError:
            return ""

    def cmd(self, command, timeout=20):
        """Send a dev command, wait for its result, return `value`."""
        return self.answer(self.send(command), command, timeout)

    def send(self, command):
        """Send a dev command without waiting; `answer` takes the number returned."""
        n = self.seq
        self.seq += 1
        self.ipc.mkdir(parents=True, exist_ok=True)
        tmp = self.ipc / "dev_cmd.tmp"
        tmp.write_text(json.dumps(command))
        os.replace(tmp, self.ipc / f"dev_cmd_{n}.json")
        return n

    def answer(self, n, command, timeout=20):
        res_path = self.ipc / f"dev_res_{n}.json"
        deadline = time.time() + timeout
        while time.time() < deadline:
            if res_path.exists():
                try:
                    res = json.loads(res_path.read_text())
                except ValueError:
                    time.sleep(POLL)
                    continue
                if not res.get("ok"):
                    raise Failure(f"{self.name}: command {command} failed: {res.get('error')}")
                return res.get("value")
            time.sleep(POLL)
        raise Failure(f"{self.name}: command {command} timed out after {timeout}s")


def cmd_all(games, command, timeout=20):
    """The same command for every game, all at the same time: their answers in order."""
    sent = [(g, g.send(command)) for g in games]
    return [g.answer(n, command, timeout) for g, n in sent]


def until(predicate, what, timeout=20, step=LOOK):
    """Poll `predicate()` until it is true: a wait on the real state instead of
    a fixed sleep. Raises Failure naming `what` after `timeout` seconds."""
    deadline = time.time() + timeout
    while time.time() < deadline:
        if predicate():
            return
        time.sleep(step)
    raise Failure(f"timed out after {timeout}s waiting for {what}")


def sha256(path):
    import hashlib
    return hashlib.sha256(Path(path).read_bytes()).hexdigest()


class Session:
    def __init__(self, games, farm_setup=False, hosting=None):
        self.farm_setup = farm_setup
        self.hosting = hosting or {}     # the scenario's HOSTING: settings other than the defaults
        self.all = games
        self.host = games[0]
        self.guests = games[1:]

    def connect(self, addr="127.0.0.1", timeout=40):
        """Host, then join every guest. Guests start at the title screen and
        join as farmhands (the only supported way); a guest already in a solo
        world is refused by the mod, so it is only joined by the old path to
        let scenarios test that refusal."""
        t0 = time.time()
        if addr == "127.0.0.1" and os.environ.get("MT_RIG_LAG"):
            addr = f"127.0.0.1:{lag_proxy().port}"
        self.host.cmd({"cmd": "session_host", **self.hosting})
        self.host.wait(lambda s: s.get("online"), "host online", timeout)
        for i, g in enumerate(self.guests):
            if g.state().get("title"):
                join_farmhand(self, g, f"Guest{i + 1}", addr, max(timeout, 90))
                dismiss_customization(g)
                if self.farm_setup:
                    g.cmd({"cmd": "tp", "room": FARM_ROOM, "x": FARM_X, "y": FARM_Y}, timeout=45)
                    # The teleport is a room change: wait for it to finish, or
                    # items dropped meanwhile are swept into lost_items.
                    wait_arrived(g, 30)
            else:
                g.cmd({"cmd": "session_join", "addr": addr})
        for g in self.all:
            g.wait(lambda s: s.get("online"), "online", timeout)
        for g in self.guests:
            g.wait(lambda s: (s.get("sync") or {}).get("adopted") and not s.get("first_save"), "host world adopted", timeout)
        PHASES["connect"] = time.time() - t0
        expect(True, f"connected: {[g.name for g in self.all]}")


LAG = None


def lag_proxy():
    """MT_RIG_LAG="delay,jitter,loss" (seconds, seconds, share): `connect` goes
    through a poor connection. One relay for this worker, until it ends."""
    global LAG
    if LAG is None:
        from gametest.lagproxy import LagProxy
        LAG = LagProxy(int(RIG_PORT), *map(float, os.environ["MT_RIG_LAG"].split(","))).__enter__()
    return LAG


def animals_ready(games, timeout=10):
    """Wait until every game knows where its animals are: a move made before
    its first look after the snapshot is taken as the snapshot's and not sent."""
    for g in games:
        g.wait(lambda s: (s.get("progress") or {}).get("places_ready"), "animal places known", timeout)


def wait_arrived(game, timeout=30, x=FARM_X, y=FARM_Y):
    """Wait until `game` stands at (x, y) and its room change has finished."""
    game.wait(lambda s: abs((s.get("x") or 0) - x) < 4 and abs((s.get("y") or 0) - y) < 4
              and not s.get("traveling"), "at the farm spot", timeout)


def settle(game, timeout=30):
    """Wait until `game` is free to play: in the world, no cutscene or menu
    holding it, no room change running."""
    free = lambda s: s.get("in_world") and not s.get("paused") and not s.get("traveling")
    # An item popup ("new item", picked up on the way) pauses the game until a
    # player presses OK: after two seconds of waiting, press it as a player would.
    deadline = time.time() + timeout
    last_try = time.time() + 2
    while time.time() < deadline:
        if game.proc is not None and game.proc.poll() is not None:
            raise Failure(f"{game.name} exited while waiting for free to play")
        if free(game.state()):
            return
        if time.time() >= last_try:
            try:
                game.cmd({"cmd": "popup_close"})
            except Failure:
                pass
            last_try = time.time() + 1
        time.sleep(LOOK)
    raise Failure(f"{game.name}: timed out after {timeout}s waiting for free to play")


def teleport(games, room, x, y, timeout=30):
    """Move every game to (x, y) in `room` and wait until it has arrived. The
    state's `loc` is a location key (a number for a player's house), so the
    arrival is recognised by the position."""
    for g in games:
        g.cmd({"cmd": "tp", "room": room, "x": x, "y": y}, timeout=45)
    for g in games:
        g.wait(lambda s: abs((s.get("x") or 0) - x) < 4 and abs((s.get("y") or 0) - y) < 4
               and not s.get("traveling"),
               f"arrived in {room}", timeout)


def dismiss_customization(guest, wait=12):
    """A new farmhand gets the character-creation screen a moment after joining,
    which pauses the game; close it so the scenario can play. Only scenarios
    with CUSTOMIZE = True get the screen at all."""
    if not guest.customize:
        return
    deadline = time.time() + wait
    while time.time() < deadline:
        if guest.cmd({"cmd": "customization_state"}).get("open"):
            guest.cmd({"cmd": "customization_close"})
            return
        time.sleep(0.5)


def join_farmhand(session, guest, name, addr="127.0.0.1", timeout=90):
    """Host is hosting; `guest` is at the title: Join as a farmhand."""
    guest.cmd({"cmd": "title_join", "addr": addr, "name": name}, timeout=45)
    guest.wait(lambda s: s.get("in_world"), "guest in the world", timeout)
    guest.wait(lambda s: s.get("online") and (s.get("sync") or {}).get("adopted") and not s.get("first_save"),
               "guest online with the host's world", timeout)


class Pool:
    """Games kept running from one scenario to the next. A game goes back into
    the pool only after a scenario passed; a failed, killed or special game is
    stopped and the next scenario boots a new one."""

    def __init__(self):
        self.games = {}

    def take(self, name, customize, fps):
        game = self.games.pop(name, None)
        if game is not None and (not game.alive() or game.customize != customize or game.fps != fps
                                 or game.memory_mb() > MAX_GAME_MB):
            if os.environ.get("MT_RIG_PHASES"):
                print(f"    note: new {name}: alive {game.alive()}, {game.memory_mb():.0f} MB", flush=True)
            game.stop()
            game = None
        return game

    def give(self, game):
        if game.alive():
            self.games[game.name] = game
        else:
            game.stop()

    def trim(self, names):
        """Stop pooled games the next scenario does not use: each one holds
        about 2 GB of memory."""
        for name in [n for n in self.games if n not in names]:
            self.games.pop(name).stop()

    def close(self):
        self.trim(())


PHASES = {}  # seconds per phase of the running scenario (MT_RIG_PHASES=1 prints them)


def expect_no_tick_errors(games):
    """A step of the mod that failed is caught, so that play goes on: a scenario
    that does not cause it on purpose (THROWS = True) fails for it."""
    for g in games:
        try:
            errors = {k: n for k, n in (g.state().get("tick_errors") or {}).items() if k != "dev"}
        except Exception:
            continue    # it quit
        if errors:
            raise AssertionError(f"{g.name}: steps of the mod failed: {errors} (see its log)")


def run_scenario(module, players, keep=False, timeout=90, pool=None, fps=FPS):
    """Start fresh instances, run one scenario, always clean up. Returns
    True (pass), False (fail) or "skip" (nothing could be tested)."""
    if not COMPANION.exists():
        raise SystemExit(f"missing {COMPANION}; build it first: cargo build --release --locked")
    name = module.NAME
    n = getattr(module, "PLAYERS", 2)
    if players:
        n = players
    names = [f"{PREFIX}p{i + 1}" for i in range(n)]
    # The host plays a new game; guests start at the title and join as farmhands.
    modes = list(getattr(module, "MODES", None) or ["new"] + ["title"] * (n - 1))
    customize = getattr(module, "CUSTOMIZE", False)
    # FRESH scenarios are about booting itself and always get new processes.
    # Three games run from the pool too: the scenarios are sorted by player
    # count, so the three-player ones follow each other and reuse the same
    # games (a game past MAX_GAME_MB is still replaced).
    if getattr(module, "FRESH", False) or customize:
        if pool:
            pool.close()
        pool = None
    elif pool:
        # A one-player scenario leaves the second game in the pool: the
        # scenarios after it use two or three.
        pool.trim(names + [f"{PREFIX}p2"])
    games = []
    ok = False
    warm = 0
    started = time.time()

    def ready(g, mode):
        if mode.startswith("title"):
            g.wait(lambda s: s.get("title"), "title screen", timeout)
        else:
            g.wait(lambda s: s.get("in_world"), "in_world", timeout)
    print(f"== {name}", flush=True)
    def reuse(game_name, mode):
        g = pool.take(game_name, customize, fps) if pool else None
        if g is not None:
            try:
                g.reset(mode)
            except (Failure, OSError, subprocess.TimeoutExpired) as e:
                print(f"    note: could not reuse {game_name} ({e}); booting a new one")
                g.stop()
                g = None
        return g
    try:
        with ThreadPoolExecutor() as at_once:
            pooled = list(at_once.map(reuse, names, modes))
        for g, game_name, mode in zip(pooled, names, modes):
            if g is not None:
                games.append(g)
                warm += 1
                continue
            # Three games booting at once can run an 8 GB machine out of
            # memory (the kernel kills one): with three or more, the
            # previous new game finishes booting first.
            if len(names) >= 3 and games:
                ready(games[-1], modes[len(games) - 1])
            g = Game(game_name)
            games.append(g)
            g.wipe()
            g.start(mode, customize=customize, size=getattr(module, "SIZE", None), fps=fps)
        for g, mode in zip(games, modes):
            ready(g, mode)
        if getattr(module, "SETUP", None) == "farm":
            for g, mode in zip(games, modes):
                if not mode.startswith("title"):
                    g.cmd({"cmd": "tp", "room": FARM_ROOM, "x": FARM_X, "y": FARM_Y}, timeout=45)
            for g, mode in zip(games, modes):
                if not mode.startswith("title"):
                    wait_arrived(g, timeout)
        PHASES["setup"] = time.time() - started
        module.run(Session(games, getattr(module, "SETUP", None) == "farm", getattr(module, "HOSTING", None)))
        if not getattr(module, "THROWS", False):
            expect_no_tick_errors(games)
        ok = True
    except Skip as e:
        print(f"    SKIP: {e}")
        ok = "skip"
    except Failure as e:
        print(f"    FAILED: {e}")
    except Exception as e:  # scenario bug or harness error
        print(f"    ERROR: {type(e).__name__}: {e}")
    finally:
        if not ok:
            save_failure(name, games)
        if not keep:
            for g in games:
                if pool and ok:
                    pool.give(g)
                else:
                    g.stop()
    word = "SKIP" if ok == "skip" else ("PASS" if ok else "FAIL")
    if os.environ.get("MT_RIG_PHASES"):
        mem = ", ".join(f"{g.name} {g.memory_mb():.0f} MB" for g in games)
        print("    phases: " + ", ".join(f"{k} {v:.1f}s" for k, v in PHASES.items()) + f"; {mem}", flush=True)
    PHASES.clear()
    print(f"== {name}: {word} ({time.time() - started:.0f}s{', warm' if warm else ''})", flush=True)
    return ok


class SharedSession(Session):
    """Players who are together already, for a scenario played after another on the same farm."""

    def connect(self, addr="127.0.0.1", timeout=40):
        expect(all(g.state().get("online") for g in self.all), f"still connected: {[g.name for g in self.all]}")


def save_failure(name, games):
    dest = RIG / "failures" / name
    shutil.rmtree(dest, ignore_errors=True)
    dest.mkdir(parents=True, exist_ok=True)
    for g in games:
        for src in (g.out, g.companion_out, g.ipc / "dev_state.json"):
            if src.exists():
                shutil.copy(src, dest / f"{g.name}_{src.name}")
        for log in (g.data / "mod_data").rglob("*.log"):
            shutil.copy(log, dest / f"{g.name}_{log.name}")
    print(f"    artifacts: {dest}")
