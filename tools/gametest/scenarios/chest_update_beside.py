"""A chest changes while a player stands right against it: it stays where it is."""
import time

from gametest import expect_equal, until

NAME = "chest_update_beside"
TAGS = ("items", "sync")
PLAYERS = 2
SETUP = "farm"


def run(session):
    session.connect()
    host, guest = session.host, session.guests[0]
    time.sleep(1)
    chest = host.cmd({"cmd": "twin_chest"})
    x, y = chest["x"], chest["y"]
    there = lambda g: g.cmd({"cmd": "object_at", "x": x, "y": y})["object"]
    until(lambda: there(guest) == there(host) != "", "the chest for both", 20)
    name = there(host)
    n = 0
    for px, py in ((x * 8 + 20, y * 8 + 8), (x * 8 - 4, y * 8 + 8), (x * 8 + 8, y * 8 + 18), (x * 8 + 8, y * 8 + 8)):
        host.cmd({"cmd": "pos", "x": px, "y": py})
        time.sleep(0.3)
        guest.cmd({"cmd": "twin_add", "x": x, "y": y, "count": 1})
        n += 1
        gone = 0
        end = time.time() + 3
        while time.time() < end:
            gone += there(host) != name
        expect_equal(gone, 0, f"the chest never vanished with the host at {px - x * 8}, {py - y * 8} of it")
        until(lambda: host.cmd({"cmd": "chest_count", "x": x, "y": y})["count"] == n, "the host to have the change", 5)
        s = host.state()
        expect_equal([round(s["x"]), round(s["y"])], [px, py], "and the host was not moved")
