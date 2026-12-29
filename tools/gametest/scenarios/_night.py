"""Helpers for the night scenarios."""
import time

from gametest import Failure, teleport

# What else to do for a game in its night, in every scenario (see _full.mechanics).
NIGHT = {"also": None}
HOME = {"cmd": "tp", "room": "player_home", "x": 100, "y": 100}


def go_home(games):
    teleport(games, HOME["room"], HOME["x"], HOME["y"])


def cal(g):
    clock = g.cmd({"cmd": "clock"})
    if "cal" not in clock:
        raise Failure(f"{g.name}: no calendar in {clock}")
    return clock["cal"]


def wait_morning(games, timeout=12):
    """Wait until every farmhand has the host's morning in place of its own.
    Not a failure if it takes longer: a scene that plays on waking holds it."""
    deadline = time.time() + timeout
    def waits(s):
        # `want`: asked for, not here yet. The calendar turns a moment before `morning` is set.
        return (s.get("night") or {}).get("morning") or (s.get("online") and (s.get("sync") or {}).get("want"))
    time.sleep(0.3)
    while time.time() < deadline:
        if not any(waits(g.state()) for g in games):
            return
        time.sleep(0.1)


def finish_night(games, cal0, timeout=150, also=None):
    """Tap each summary's button as soon as it is usable until every
    calendar has moved on. Returns when all are in the host's new day. `also(g)` runs
    each round for a game still in the night."""
    also = also or NIGHT["also"]
    deadline = time.time() + timeout
    while time.time() < deadline:
        for g in games:
            if cal(g) == cal0:
                if also:
                    also(g)
                g.cmd({"cmd": "summary_next"})
        if all(cal(g) != cal0 for g in games):
            wait_morning(games)
            return
        time.sleep(0.05)
    raise Failure(f"night did not finish: {[ (g.name, cal(g)) for g in games ]}")
