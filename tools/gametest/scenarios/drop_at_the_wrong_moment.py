"""What was on its way when the connection dropped is not lost: the day's town rank
points, the coins of a Tesserae Tree, and the shipping bin of a host whose own
server went away during the night summary."""
import time

from gametest import expect, expect_equal, settle, until
from gametest.scenarios._night import cal, finish_night, go_home
from gametest.scenarios._wallet import bin_baselined, bin_same, gold

NAME = "drop_at_the_wrong_moment"
TAGS = ("progress", "wallet", "items")
PLAYERS = 2
HOSTING = {"wallet": "separate"}
SETUP = "farm"
C = {"cmd": "renown"}


def back(guest):
    guest.restart_companion()
    guest.wait(lambda s: not s.get("online"), "the drop", 30)
    guest.wait(lambda s: s.get("online") and (s.get("sync") or {}).get("adopted"), "the farmhand back", 90)


def run(session):
    session.connect()
    host, guest = session.all

    # The host's answer about the tree is lost: the tree is ready again.
    at = host.cmd({"cmd": "place_free", "object": "tesserae_tree"})
    tree = {"cmd": "tesserae", "x": at["x"], "y": at["y"]}
    until(lambda: guest.cmd({"cmd": "object_at", "x": at["x"], "y": at["y"]})["object"] == "tesserae_tree", "the farmhand to have the tree", 15)
    host.cmd({**tree, "grow": True})
    until(lambda: guest.cmd(tree)["ready"], "the farmhand to see it ready", 15)
    guest.cmd({**tree, "lose": True, "shake": True})
    until(lambda: not host.cmd(tree)["ready"], "the host to have granted it", 10)
    back(guest)
    until(lambda: host.cmd(tree)["ready"] and guest.cmd(tree)["ready"], "the tree to be ready again", 20)
    guest.cmd({**tree, "lose": False, "shake": True})
    until(lambda: any(i["item"] == "tree_coin" for i in guest.cmd({"cmd": "items_near"})["items"]), "the coins", 10)
    back(guest)
    time.sleep(2)
    expect(not host.cmd(tree)["ready"], "used once, also after another drop")

    # The answer finds the farmhand somewhere else: the tree is ready again.
    host.cmd({**tree, "grow": True})
    until(lambda: guest.cmd(tree)["ready"], "the farmhand to see it ready once more", 15)
    guest.cmd({**tree, "shake": True, "leave": True})
    settle(guest)
    time.sleep(1)
    expect(host.cmd(tree)["ready"], "a tree nobody shook is still ready")
    guest.cmd({"cmd": "tp", "room": "farm", "x": 800, "y": 800})
    settle(guest)
    host.cmd({"cmd": "items_clear"})

    # The report of the day's town rank is lost.
    until(lambda: guest.cmd(C)["effective"] == host.cmd(C)["effective"], "one rank", 15)
    start = host.cmd(C)["effective"]
    guest.cmd({"cmd": "renown", "museum": True, "lose": True})
    go_home(session.all)
    c0 = cal(host)
    for g in session.all:
        g.cmd({"cmd": "bed", "action": "sleep"})
    finish_night(session.all, c0)
    for g in session.all:
        settle(g)
    expect(guest.cmd(C)["owed"], "the farmhand still owes the farm its points")
    back(guest)
    until(lambda: host.cmd(C)["renown"] == start + 5 == guest.cmd(C)["renown"], "the points to be the farm's", 20)
    expect(not guest.cmd(C)["owed"], "and no longer owed")

    # The host faints; its line goes away while its summary waits.
    for g in session.all:
        g.cmd({"cmd": "tp", "room": "farm", "x": 800, "y": 800})
        settle(g)
    bin_baselined(session.all)
    host.cmd({"cmd": "bin_put", "count": 4})
    total = bin_same(session.all)
    before = gold(host)
    go_home(session.all)
    host.cmd({"cmd": "faint"})
    host.wait(lambda s: (s.get("night") or {}).get("eod_button"), "the host's summary", 60)
    time.sleep(2)
    c0 = cal(host)
    host.stop_companion()
    host.wait(lambda s: not s.get("online"), "the host's line to be gone", 30)
    finish_night([host], c0)
    until(lambda: gold(host) - before == total, "the host to be paid the whole bin", 20)
    time.sleep(2)
    expect_equal(gold(host) - before, total, "once")
