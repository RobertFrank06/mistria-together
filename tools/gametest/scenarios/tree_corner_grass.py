"""Grass in the free corner of a tree has the same top-left cell as the tree. Hitting
or felling the tree must reach the other game as that, and cutting the grass too."""
import time

from gametest import FARM_X, FARM_Y, expect, expect_equal, until

NAME = "tree_corner_grass"
TAGS = ("sync",)
PLAYERS = 2
SETUP = "farm"
TREE, GRASS = "tree_oak", "grass_small"


def at(g, x, y):
    return g.cmd({"cmd": "cell", "x": x, "y": y})["obj"]


def run(session):
    session.connect()
    host, guest = session.host, session.guests[0]
    bx, by = FARM_X // 8 - 4, FARM_Y // 8 + 6
    for xx in range(bx - 2, bx + 10):
        for yy in range(by - 2, by + 8):
            if at(host, xx, yy):
                host.cmd({"cmd": "erase", "x": xx, "y": yy})
    trunk = (bx + 2, by + 2)

    def plant(what, x, y):
        host.cmd({"cmd": "put", "x": x, "y": y, "object": what})
        time.sleep(0.3)

    plant(TREE, bx, by)
    expect_equal(at(host, *trunk), TREE, "a tree on the host's farm")
    plant(GRASS, bx, by)
    if at(host, bx, by) != GRASS:
        host.cmd({"cmd": "grass_ground", "x": bx, "y": by})
        plant(GRASS, bx, by)
    expect_equal(at(host, bx, by), GRASS, "and grass in its corner")
    until(lambda: at(guest, *trunk) == TREE and at(guest, bx, by) == GRASS, "both to reach the farmhand", 15)
    time.sleep(1)
    # The farmhand fells the tree: it goes for the host, the grass stays.
    guest.cmd({"cmd": "erase", "x": trunk[0], "y": trunk[1]})
    until(lambda: at(host, *trunk) == "", "the felled tree to go for the host", 10)
    time.sleep(1)
    expect_equal([at(g, bx, by) for g in session.all], [GRASS, GRASS], "the grass stays for both")
    # Again, and this time the grass goes first.
    plant(TREE, bx, by)
    until(lambda: at(guest, *trunk) == TREE, "the new tree to reach the farmhand", 10)
    time.sleep(1)
    guest.cmd({"cmd": "erase", "x": bx, "y": by})
    until(lambda: at(host, bx, by) == "", "the cut grass to go for the host", 10)
    time.sleep(1)
    expect_equal([at(g, *trunk) for g in session.all], [TREE, TREE], "the tree stays for both")
    guest.cmd({"cmd": "erase", "x": trunk[0], "y": trunk[1]})
    until(lambda: at(host, *trunk) == "", "and then the tree", 10)
    expect(at(guest, *trunk) == "", "it is gone for the farmhand too")
