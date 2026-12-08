"""Changes made on either side show up on the other: near the players within 5 s, far away within 20 s."""
from gametest import expect, expect_same_world

NAME = "live_changes"
TAGS = ("sync",)
QUICK = True
PLAYERS = 2
SETUP = "farm"


def run(session):
    session.connect()
    host, guest = session.host, session.guests[0]
    objs = host.cmd({"cmd": "find"})["objects"]
    expect(len(objs) >= 2, "farm has at least two objects near the start")
    a, b = objs[0], objs[1]
    host.cmd({"cmd": "erase", "x": a["x"], "y": a["y"]})
    host.cmd({"cmd": "till", "x": 810 // 8, "y": 810 // 8})
    host.cmd({"cmd": "water", "x": 810 // 8, "y": 810 // 8})
    guest.cmd({"cmd": "erase", "x": b["x"], "y": b["y"]})
    guest.cmd({"cmd": "till", "x": 830 // 8, "y": 830 // 8})
    expect_same_world(session.all, "near", timeout=5)
    # The two erased objects stand far from both players: only the background
    # sweep finds them (X16), so compare the whole grid.
    expect_same_world(session.all, "grid", timeout=20)
