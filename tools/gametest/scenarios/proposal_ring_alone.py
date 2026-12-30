"""The guard that gives shared chests their rings back (proposal_ring) knows what lay
there while friends played. What the host took out alone since then stays out."""
import time

from gametest import expect_equal, settle, until

NAME = "proposal_ring_alone"
TAGS = ("progress", "items")
PLAYERS = 2
SETUP = "farm"


def run(session):
    session.connect()
    host, guest = session.host, session.guests[0]
    at = host.cmd({"cmd": "twin_chest"})
    chest = {"x": at["x"], "y": at["y"]}
    host.cmd({"cmd": "ring_in_chest", **chest})
    until(lambda: guest.cmd({"cmd": "ring_count", **chest})["count"] == 1, "the ring in the shared chest", 15)
    time.sleep(1.5)
    guest.cmd({"cmd": "session_off"})
    host.wait(lambda s: not s.get("peers"), "the farmhand left", 20)
    host.cmd({"cmd": "ring_in_chest", **chest, "take": True})
    host.cmd({"cmd": "propose"})
    guest.cmd({"cmd": "session_join", "addr": "127.0.0.1"})
    guest.wait(lambda s: s.get("online"), "the farmhand back", 40)
    settle(guest, 60)
    time.sleep(2)
    expect_equal(host.cmd({"cmd": "ring_count", **chest})["count"], 0, "no ring out of nothing in the chest")
