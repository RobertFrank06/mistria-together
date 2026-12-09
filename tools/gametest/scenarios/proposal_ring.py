"""A farmhand proposes (`process_proposal`). The game then removes every
engagement ring from the world (`remove_item_from_world`: inventories,
chests, the floor), which in single player only ever finds the proposer's
spare rings. With a shared farm it must not take the host's ring out of a
shared chest. The engagement and wedding date are the farmhand's own."""
import time

from gametest import expect

NAME = "proposal_ring"
TAGS = ("progress", "items")
PLAYERS = 2
SETUP = "farm"
MANUAL = True   # a known gap (TODO.md 1h); run it by name


def run(session):
    session.connect()
    host, guest = session.host, session.guests[0]
    at = host.cmd({"cmd": "twin_chest"})
    x, y = at["x"], at["y"]
    host.cmd({"cmd": "ring_in_chest", "x": x, "y": y})
    deadline = time.time() + 15
    while time.time() < deadline and guest.cmd({"cmd": "ring_count", "x": x, "y": y})["count"] != 1:
        time.sleep(0.5)
    expect(guest.cmd({"cmd": "ring_count", "x": x, "y": y})["count"] == 1, "the host's ring is in the shared chest on both")
    p = guest.cmd({"cmd": "propose"})
    print(f"    the farmhand proposed: {p}")
    time.sleep(8)
    h = host.cmd({"cmd": "ring_count", "x": x, "y": y})["count"]
    f = guest.cmd({"cmd": "ring_count", "x": x, "y": y})["count"]
    print(f"    rings in the shared chest: host {h}, farmhand {f}")
    expect(p["wedding"] is not None, "the farmhand has a wedding date")
    expect(h == 1, "the host's ring is still in the shared chest")
