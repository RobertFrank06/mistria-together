"""Apiaries and terrariums (`factory` objects) keep their contents in the
object, like a chest but without the chest lock. What one player puts in, the
other sees, both ways."""
import time

from gametest import expect

NAME = "apiary_shared"
TAGS = ("sync", "items")
PLAYERS = 2
SETUP = "farm"


def wait_count(g, x, y, want, timeout=15):
    deadline = time.time() + timeout
    n = None
    while time.time() < deadline:
        n = g.cmd({"cmd": "chest_count", "x": x, "y": y})["count"]
        if n == want:
            return n
        time.sleep(0.5)
    return n


def run(session):
    session.connect()
    host, guest = session.host, session.guests[0]
    for obj in ("apiary", "terrarium"):
        at = host.cmd({"cmd": "place_free", "object": obj})
        x, y = at["x"], at["y"]
        expect(wait_count(guest, x, y, 0) == 0, f"the farmhand has the {obj}")
        host.cmd({"cmd": "twin_add", "x": x, "y": y, "count": 2})
        n = wait_count(guest, x, y, 2)
        expect(n == 2, f"what the host put in the {obj} reaches the farmhand ({n})")
        guest.cmd({"cmd": "twin_add", "x": x, "y": y, "count": 1})
        n = wait_count(host, x, y, 3)
        expect(n == 3, f"what the farmhand put in reaches the host ({n})")
