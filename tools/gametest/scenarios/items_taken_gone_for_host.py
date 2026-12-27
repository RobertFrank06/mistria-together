"""A farmhand picks an item up while the host only looks on: it is gone from
the host's ground too, and the host leaving and coming back does not bring a
second one."""
import time

from gametest import FARM_ROOM, FARM_X, FARM_Y, expect_equal, settle, teleport, until

NAME = "items_taken_gone_for_host"
TAGS = ("items",)
QUICK = True
PLAYERS = 2
SETUP = "farm"


def near(g):
    return g.cmd({"cmd": "items_near"})["items"]


def run(session):
    session.connect()
    host, guest = session.host, session.guests[0]
    host.cmd({"cmd": "drop"})
    until(lambda: near(host) and near(guest), "the item to lie there for both")
    time.sleep(1)
    guest.cmd({"cmd": "pickup_nearest"})
    until(lambda: not near(guest), "the farmhand to have it", 10)
    time.sleep(1)
    left = len(near(host))
    teleport([host], "player_home", 100, 100)
    time.sleep(3)
    teleport([host], FARM_ROOM, FARM_X, FARM_Y)
    settle(host, 30)
    time.sleep(3)
    print(f"    on the host's ground: {left} after the pickup, {len(near(host))} after leaving and returning; farmhand's: {len(near(guest))}")
    expect_equal(len(near(host)) + len(near(guest)), 0, "no second item after the host left and returned")
    expect_equal(left, 0, "gone from the host's ground at once")
