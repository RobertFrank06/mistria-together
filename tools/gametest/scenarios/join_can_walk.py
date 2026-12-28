"""A farmhand who has joined can walk away from where it is: its bed is in the
host's house, and it once came out of it into the corner of the walls. The
other scenarios move it with `tp` and cannot see this."""
import time

from gametest import expect, expect_equal, settle, until
from gametest.scenarios._night import cal, finish_night

NAME = "join_can_walk"
TAGS = ("farmhand", "night")
PLAYERS = 2
MODES = ["new", "title"]
L = {"cmd": "lying"}


def walks(g, when):
    """Hold each direction for a second: at least one must lead away."""
    settle(g)
    until(lambda: not g.cmd(L)["asleep"], f"{g.name} is awake", 15)
    time.sleep(1)
    start = g.cmd(L)
    print(f"    {when}: at {start['x']:.0f}, {start['y']:.0f}")
    expect(start["open"], f"{g.name} stands where it can walk away ({when})")
    far = 0
    for key in ("Down", "Right", "Left", "Up"):
        g.cmd({"cmd": "key", "key": key, "frames": 60})
        time.sleep(1.3)
        now = g.cmd(L)
        far = max(far, abs(now["x"] - start["x"]) + abs(now["y"] - start["y"]))
    expect(far >= 30, f"and does ({far:.0f} pixels, {when})")


def run(session):
    session.connect()
    host, guest = session.host, session.guests[0]
    walks(guest, "after joining")
    c0 = cal(host)
    for g in session.all:
        g.cmd({"cmd": "tp", "room": "player_home", "x": 184, "y": 244})
    for g in session.all:
        settle(g)
        g.cmd({"cmd": "bed", "action": "sleep"})
    finish_night(session.all, c0)
    for g in session.all:
        walks(g, "after a night")
        expect_equal(g.state()["tick_errors"], {}, f"no errors on {g.name}")
