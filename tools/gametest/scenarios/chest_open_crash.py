"""A farmhand's game crashes with a chest open: what it had just put in or taken out is
in one place, not in both or in none."""
from gametest import expect_equal, join_farmhand, settle, until

NAME = "chest_open_crash"
TAGS = ("farmhand", "items")
PLAYERS = 2
MODES = ["new", "title"]
ITEM = "turnip"


def run(session):
    host, guest = session.host, session.guests[0]
    host.cmd({"cmd": "session_host"})
    host.wait(lambda s: s.get("online"), "host online", 40)
    join_farmhand(session, guest, "Mia")
    settle(guest, 60)
    for g in session.all:
        g.cmd({"cmd": "tp", "room": "farm", "x": 800, "y": 800})
    for g in session.all:
        settle(g)
    at = host.cmd({"cmd": "twin_chest"})
    chest = {"x": at["x"], "y": at["y"], "item": ITEM}
    guest.cmd({"cmd": "bag_take", "item": ITEM})
    guest.cmd({"cmd": "give", "item": ITEM, "count": 3})
    until(lambda: host.cmd({"cmd": "bag_known", "item": ITEM})["n"] == 3, "the host to know of the three", 10)
    until(lambda: guest.cmd({"cmd": "ring_count", **chest})["count"] is not None, "the chest at the farmhand", 10)
    guest.cmd({"cmd": "chest_open", "x": at["x"], "y": at["y"]})
    until(lambda: guest.cmd({"cmd": "chest_state"})["menu"], "the chest to open", 10)
    guest.cmd({"cmd": "bag_take", "item": ITEM})
    guest.cmd({"cmd": "ring_in_chest", **chest, "count": 3})
    until(lambda: host.cmd({"cmd": "ring_count", **chest})["count"] == 3, "the three in the host's chest", 10)
    until(lambda: host.cmd({"cmd": "bag_known", "item": ITEM})["n"] == 0, "and no longer in the bag it knows", 3)
    guest.cmd({"cmd": "exit_unsaved"})
    guest.wait(lambda s: s.get("title"), "the farmhand at the title", 60)
    join_farmhand(session, guest, "")
    settle(guest, 60)
    n = guest.cmd({"cmd": "bag_count", "item": ITEM})["n"] + host.cmd({"cmd": "ring_count", **chest})["count"]
    expect_equal(n, 3, "still three in all")
