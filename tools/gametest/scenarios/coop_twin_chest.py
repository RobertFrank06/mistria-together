"""X62: two small coops share a location id. A chest change in coop B made
while the other player stands in coop A is not lost and draws nothing in A: once
that player leaves coop A, its copy of coop B has the new state."""
import time

from gametest import expect, expect_equal, until
from gametest.scenarios._night import go_home

NAME = "coop_twin_chest"
TAGS = ("sync", "items")
PLAYERS = 2
SETUP = "farm"


def run(session):
    host, guest = session.host, session.guests[0]
    host.cmd({"cmd": "animal_add"})
    host.cmd({"cmd": "animal_add"})
    dyns = host.cmd({"cmd": "coops"})["dyns"]
    expect(len(dyns) >= 2, f"the host has two small coops ({dyns})")
    a, b = dyns[0], dyns[1]
    session.connect()
    time.sleep(1)
    host.cmd({"cmd": "goto_dyn", "dyn": b})
    until(lambda: host.cmd({"cmd": "coops"})["here"] == b, "the host in coop B", 20)
    chest = host.cmd({"cmd": "twin_chest"})
    x, y = chest["x"], chest["y"]
    host.cmd({"cmd": "twin_add", "x": x, "y": y, "count": 3})
    until(lambda: guest.cmd({"cmd": "twin_count", "dyn": b, "x": x, "y": y})["count"] == 3,
          "the guest has coop B's chest with 3 turnips", 30)
    guest.cmd({"cmd": "goto_dyn", "dyn": a})
    until(lambda: guest.cmd({"cmd": "coops"})["here"] == a, "the guest in coop A", 20)
    time.sleep(2)
    host.cmd({"cmd": "twin_add", "x": x, "y": y, "count": 4})
    time.sleep(3)   # nothing must happen in coop A
    inside = guest.cmd({"cmd": "twin_count", "dyn": b, "x": x, "y": y})
    expect(not inside["here_obj"], f"no copy of B's chest stands in coop A ({inside})")
    expect(inside["count"] != 0, f"coop B's chest is not emptied while the guest is in A ({inside})")
    # A new object placed in coop B meanwhile is not drawn in coop A.
    second = host.cmd({"cmd": "twin_chest"})
    time.sleep(3)   # nothing must be drawn in coop A
    ph = guest.cmd({"cmd": "twin_count", "dyn": b, "x": second["x"], "y": second["y"]})
    expect(not ph["drawn"], f"coop B's new chest is not drawn in coop A ({ph})")
    go_home([guest])
    until(lambda: guest.cmd({"cmd": "twin_count", "dyn": b, "x": second["x"], "y": second["y"]})["count"] == 0,
          "the guest has coop B's new chest after it left coop A", 30)
    until(lambda: guest.cmd({"cmd": "twin_count", "dyn": b, "x": x, "y": y})["count"] == 7,
          "the guest's copy of B's chest has 7 turnips after it left coop A", 30)
    expect_equal(guest.cmd({"cmd": "twin_count", "dyn": b, "x": x, "y": y})["count"], 7, "B's chest on the guest")
