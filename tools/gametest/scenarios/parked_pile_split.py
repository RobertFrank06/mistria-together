"""A dropped pile bigger than a full stack, waiting in a room nobody is in: the game
stops for a dropped item that holds more than a stack, so it must come out as
several, the same ones in both games."""
import time

from gametest import FARM_ROOM, FARM_X, FARM_Y, expect_equal, teleport, until
from gametest.scenarios._night import go_home

NAME = "parked_pile_split"
TAGS = ("items",)
PLAYERS = 2
SETUP = "farm"
ITEM = "sword_gold"     # one to a stack


def lying(g):
    return sum(1 for i in g.cmd({"cmd": "items_near"})["items"] if i["item"] == ITEM)


def run(session):
    session.connect()
    go_home(session.all)
    session.host.cmd({"cmd": "park_pile", "item": ITEM, "count": 3, "x": FARM_X + 120, "y": FARM_Y})
    time.sleep(2)       # parked items are shared once a second
    for g in session.all:
        teleport([g], FARM_ROOM, FARM_X, FARM_Y, 40)
        until(lambda g=g: lying(g) == 3, f"{g.name} to see three single items", 15)
    for g in session.all:
        expect_equal(g.state()["tick_errors"], {}, f"{g.name}: no errors")
