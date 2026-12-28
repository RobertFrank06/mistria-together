"""Two players fell the same tree or break the same rock before either has heard of
the other's blow: what drops out of it lies there once, not twice."""
import threading
import time

from gametest import expect, expect_equal, expect_same_world, until
from gametest.scenarios.live_conflict import at, sturdy_objects

NAME = "fell_at_once"
TAGS = ("sync", "items")
PLAYERS = 2
SETUP = "farm"
ITEM = "hard_wood"


def here(g):
    """Those on the ground."""
    return sum(1 for i in g.cmd({"cmd": "items_near"})["items"] if i["item"] == ITEM)


def bags(session):
    """Those a player has picked up."""
    return sum(g.cmd({"cmd": "bag_count", "item": ITEM})["n"] for g in session.all)


def run(session):
    session.connect()
    host, guest = session.all
    expect_same_world(session.all, "near", timeout=10)
    targets = sturdy_objects(host)
    expect(len(targets) >= 3, f"three sturdy objects near the start ({len(targets)})")
    time.sleep(3)

    # The host first; the farmhand has not heard of it.
    x, y = targets[0]
    guest.cmd({"cmd": "hold_world", "on": True})
    host.cmd({"cmd": "fell", "x": x, "y": y, "item": ITEM})
    time.sleep(0.5)
    guest.cmd({"cmd": "fell", "x": x, "y": y, "item": ITEM})
    time.sleep(1.5)
    guest.cmd({"cmd": "hold_world", "on": False})
    time.sleep(2)
    until(lambda: here(host) == here(guest), "the same drops for both", 5)
    expect_equal(here(host) + bags(session), 1, "one tree, one drop (the host was first)")
    expect(at(host, x, y) is None and at(guest, x, y) is None, "it is gone for both")

    # Both within the same moment.
    n = 1
    for x, y in targets[1:3]:
        ts = [threading.Thread(target=g.cmd, args=({"cmd": "fell", "x": x, "y": y, "item": ITEM},)) for g in session.all]
        [t.start() for t in ts]
        [t.join() for t in ts]
        n += 1
        time.sleep(2.5)
        until(lambda: here(host) == here(guest), "the same drops for both", 5)
        expect_equal(here(host) + bags(session), n, "one more, not two")

    for g in session.all:
        expect(not g.state()["tick_errors"], f"no errors on {g.name}")
