"""Two players through the same door stand beside each other, not inside each
other: whoever arrives where another stands takes a step aside."""
import time

from gametest import expect, settle, until

NAME = "door_side_by_side"
TAGS = ("sync", "smoke")
PLAYERS = 2
SETUP = "farm"
L = {"cmd": "lying"}
IN = {"cmd": "tp", "room": "player_home", "x": 160, "y": 190, "aside": True}


def gap(session):
    h, g = (p.cmd(L) for p in session.all)
    return max(abs(h["x"] - g["x"]), abs(h["y"] - g["y"]))


def run(session):
    session.connect()
    host, guest = session.all
    for first, second in ((host, guest), (guest, host)):
        for g in session.all:
            g.cmd({"cmd": "tp", "room": "farm", "x": 800, "y": 800})
            settle(g)
        for g in session.all:       # nobody still sees the other one at the door
            g.wait(lambda s: all(p.get("loc") == s.get("loc") for p in s["peers"]), "both outside", 10)
        first.cmd(IN)
        settle(first)
        time.sleep(1)       # there first, not at the same moment
        second.cmd(IN)
        settle(second)
        until(lambda: gap(session) >= 12, f"{second.name} to step aside", 5)
        x = first.cmd(L)["x"]
        expect(x == 160, f"{first.name}, who was there first, stays (at {x})")
        expect(second.cmd(L)["open"], f"{second.name} can walk on")
    for g in session.all:
        g.cmd({"cmd": "tp", "room": "farm", "x": 800, "y": 800})
        settle(g)
    for g in session.all:
        g.cmd(IN)
    until(lambda: gap(session) >= 12, "one of two at the same moment to step aside", 10)
