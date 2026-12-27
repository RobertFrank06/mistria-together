"""Crafting takes ingredients from the bag, then from every chest on the farm.
A farmhand crafting from a shared chest empties it for everybody, also while
the host has that chest open (crafting does not ask for the chest lock), and
no ingredient comes back when the host closes it."""
import time

from gametest import Failure, expect, expect_equal, until

NAME = "craft_from_chest"
TAGS = ("items", "sync")
PLAYERS = 2
SETUP = "farm"


def count(game, x, y):
    return game.cmd({"cmd": "chest_count", "x": x, "y": y})["count"]


def run(session):
    session.connect()
    host, guest = session.host, session.guests[0]
    time.sleep(1)
    chest = host.cmd({"cmd": "twin_chest"})
    x, y = chest["x"], chest["y"]
    host.cmd({"cmd": "twin_add", "x": x, "y": y, "count": 6})
    until(lambda: count(guest, x, y) == 6, "the guest has the chest with 6 turnips", 30)
    expect_equal(guest.cmd({"cmd": "inv_count"})["count"], 0, "the guest carries no turnips")

    # Crafting while nobody has the chest open.
    r = guest.cmd({"cmd": "craft_turnips", "count": 2})
    expect(r["ok"], f"the guest can pay 2 turnips from the chest ({r})")
    until(lambda: count(host, x, y) == 4, "the host's chest is down to 4", 30)
    expect_equal(count(guest, x, y), 4, "the guest's chest is down to 4")

    # Crafting while the host has the chest open.
    host.cmd({"cmd": "chest_open", "x": x, "y": y})
    until(lambda: host.cmd({"cmd": "chest_state"})["menu"], "the host's chest menu to open")
    r = guest.cmd({"cmd": "craft_turnips", "count": 3})
    expect(r["ok"], f"the guest can pay 3 turnips from the chest ({r})")
    time.sleep(2)
    # The menu the host has open works on the chest in the room, not on the
    # version the craft replaced (what is put into that one would be lost).
    now = host.cmd({"cmd": "chest_in_room"})
    expect(now["held"] and now["live"], f"the open chest is still the one in the room ({now})")
    host.cmd({"cmd": "chest_close"})
    until(lambda: not host.cmd({"cmd": "chest_state"})["menu"], "the host's chest menu to close")
    try:
        until(lambda: count(host, x, y) == 1 and count(guest, x, y) == 1, "both chests to hold what is left", 20, step=0.3)
    except Failure:
        pass   # reported below
    time.sleep(1.5)   # a late copy would show right after
    expect_equal(count(host, x, y), 1, "the host's chest holds what is left after both crafts")
    expect_equal(count(guest, x, y), 1, "the guest's chest holds what is left after both crafts")
    total = count(host, x, y) + host.cmd({"cmd": "inv_count"})["count"] + guest.cmd({"cmd": "inv_count"})["count"]
    expect_equal(total, 1, "no turnip was made or lost")
