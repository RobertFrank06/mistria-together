"""An animal gets its hearts for being outside also when only the farmhand sees it
on the farm: the game gives them where a player looks at it."""
import time

from gametest import expect, expect_equal, settle, until
from gametest.scenarios.animal_products import night

NAME = "animal_outdoor_hearts"
TAGS = ("animals", "progress")
PLAYERS = 2
SETUP = "farm"


def hearts(g):
    return g.cmd({"cmd": "animal_air"})


def run(session):
    session.connect()
    host, guest = session.all
    host.cmd({"cmd": "animal_add"})
    night(session)
    until(lambda: not guest.state()["sync"]["want"], "the farmhand's copy of this morning's farm", 30)
    host.cmd({"cmd": "tp", "room": "town", "x": 800, "y": 800})
    settle(host)
    guest.cmd({"cmd": "tp", "room": "farm", "x": 800, "y": 800})
    settle(guest)
    before = hearts(host)
    expect(not before["out"], "it was not outside yet")
    time.sleep(2)
    guest.cmd({"cmd": "animal_carry", "step": "out"})
    guest.cmd({"cmd": "tp", "room": "player_home", "x": 160, "y": 190})
    settle(guest)
    guest.cmd({"cmd": "tp", "room": "farm", "x": 800, "y": 800})
    settle(guest)
    until(lambda: hearts(guest)["out"] and hearts(guest)["hp"] != before["hp"], "its hearts in the farmhand's game", 10)
    until(lambda: hearts(host)["out"], "the host to hear that it was outside", 10)
    expect_equal(hearts(host)["hp"], hearts(guest)["hp"], "the same hearts in the host's game, whose night counts")
    host.cmd({"cmd": "tp", "room": "farm", "x": 800, "y": 800})
    settle(host)
    time.sleep(3)
    expect_equal(hearts(host)["hp"], hearts(guest)["hp"], "not a second time when the host comes")
