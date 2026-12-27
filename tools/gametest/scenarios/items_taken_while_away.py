"""A farmhand sees an item, goes into its house, and the host takes it
meanwhile: it does not lie there again when the farmhand comes back. One that
nobody took does."""
import time

from gametest import FARM_ROOM, FARM_X, FARM_Y, expect_equal, settle, teleport, until

NAME = "items_taken_while_away"
TAGS = ("items",)
PLAYERS = 2
SETUP = "farm"


def kinds(g):
    return sorted(i["item"] for i in g.cmd({"cmd": "items_near"})["items"])


def away_and_back(host, guest, take):
    teleport([guest], "player_home", 100, 100)
    time.sleep(2)
    if take:
        host.cmd({"cmd": "pickup_nearest"})
        until(lambda: len(kinds(host)) == 1, "the host to take one of the two", 10)
    left = kinds(host)
    teleport([guest], FARM_ROOM, FARM_X, FARM_Y)
    settle(guest, 30)
    time.sleep(4)
    return left


def run(session):
    session.connect()
    host, guest = session.host, session.guests[0]
    host.cmd({"cmd": "drop"})
    host.cmd({"cmd": "drop", "item": "potato", "dx": -220})
    until(lambda: len(kinds(host)) == 2 and len(kinds(guest)) == 2, "both items to lie there for both")
    time.sleep(2)
    left = away_and_back(host, guest, False)
    expect_equal(kinds(guest), left, "both still lie there after the farmhand was away")
    left = away_and_back(host, guest, True)
    expect_equal(kinds(guest), left, "only the one nobody took lies there")
