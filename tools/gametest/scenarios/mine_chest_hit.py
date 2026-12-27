"""A treasure chest on a shared mine floor is hit (a missed swing) and not
opened: it is the same chest with the same hits left for both players, and it
still opens for both."""
import time

from gametest import expect, expect_same_world, until
from gametest.scenarios._mines import enter
from gametest.scenarios.mine_chest_shared import chest

NAME = "mine_chest_hit"
TAGS = ("mines",)
PLAYERS = 2
SETUP = "farm"


def run(session):
    session.connect()
    enter(session, [1, 1])
    host, guest = session.host, session.guests[0]
    s = host.state()
    put = chest(host, int(s["x"]) // 8 + 6, int(s["y"]) // 8, put=True)
    x, y = put["x"], put["y"]
    until(lambda: chest(guest, x, y)["object"] != "", "the farmhand to have the chest", 15)
    time.sleep(2)
    guest.cmd({"cmd": "hit", "x": x, "y": y})
    time.sleep(3)
    expect_same_world(session.all, "grid", timeout=10)
    chest(host, x, y, open=True)
    until(lambda: chest(host, x, y)["open"], "the host's chest to open", 10)
    until(lambda: chest(guest, x, y)["open"], "the farmhand's too", 10)
    expect(chest(guest, x, y)["drawn_open"], "and it is drawn open")
    time.sleep(2)
    expect_same_world(session.all, "grid", timeout=10)
