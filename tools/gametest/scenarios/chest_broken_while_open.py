"""One player breaks a chest the other has open: the menu closes, or whatever is put in
after that would lie in a chest that is not there any more."""
from gametest import expect, settle, until

NAME = "chest_broken_while_open"
TAGS = ("items", "sync")
PLAYERS = 2
SETUP = "farm"


def run(session):
    session.connect()
    host, guest = session.all
    for owner, other in ((guest, host), (host, guest)):
        for g in session.all:
            g.cmd({"cmd": "tp", "room": "farm", "x": 800, "y": 800})
        for g in session.all:
            settle(g)
        at = host.cmd({"cmd": "twin_chest"})
        until(lambda: guest.cmd({"cmd": "ring_count", "x": at["x"], "y": at["y"], "item": "turnip"})["count"] is not None, "the chest at the farmhand", 10)
        owner.cmd({"cmd": "chest_open", "x": at["x"], "y": at["y"]})
        until(lambda: owner.cmd({"cmd": "chest_state"})["menu"], "the chest to open", 10)
        other.cmd({"cmd": "erase", "x": at["x"], "y": at["y"]})
        until(lambda: not owner.cmd({"cmd": "object_at", "x": at["x"], "y": at["y"]})["object"], "the chest to be gone for both", 10)
        until(lambda: not owner.cmd({"cmd": "shop_menu"})["storage"], "its menu to close", 5)
        settle(owner)
        expect(not owner.state()["tick_errors"], "no errors")
