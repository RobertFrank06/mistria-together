"""What a player throws out of the bag, shakes out of a tree or throws into a chest is the
same thing for everyone: the other sees it, can pick it up, and nothing is there twice."""
import time

from gametest import expect, expect_equal, expect_same_world, settle, until
from gametest.scenarios._wallet import bin_baselined
from gametest.scenarios.fell_at_once import targets
from gametest.scenarios.monsters_special import play_on

NAME = "thrown_to_friend"
TAGS = ("items", "sync")
QUICK = True
PLAYERS = 2
SETUP = "farm"


def bag(g, item="potato"):
    return g.cmd({"cmd": "bag_count", "item": item})["n"]


def ground(g, item):
    return sorted((i["gid"], round(i["x"] / 8), round(i["y"] / 8)) for i in g.cmd({"cmd": "items_near"})["items"] if i["item"] == item)


def stand(g, x, y):
    g.cmd({"cmd": "pos", "x": x, "y": y})
    time.sleep(0.3)


def run(session):
    session.connect()
    host, guest = session.all
    expect_same_world(session.all, "near", timeout=10)
    me = host.state()
    x, y = me["x"], me["y"]
    for a, b in ((host, guest), (guest, host)):
        # Somebody well out of reach sees it lie there, then fetches it.
        stand(a, x, y)
        stand(b, x, y + 160)
        a.cmd({"cmd": "give", "item": "potato", "count": 3, "hold": True})
        a.cmd({"cmd": "throw"})
        until(lambda: play_on(a), "no first-time popup", 5)
        until(lambda: ground(a, "potato"), "it to fly", 5)
        stand(a, x, y + 200)    # it may bounce back into reach
        until(lambda: ground(b, "potato"), f"{b.name} to see what {a.name} threw", 10)
        expect_equal(bag(a), 0, f"{a.name} threw it away")
        time.sleep(1)
        lies = ground(b, "potato")
        expect(len(lies) == 1 and lies[0][0] != "", f"one stack, known to all ({lies})")
        # Out of the room and back: still that one stack.
        a.cmd({"cmd": "tp", "room": "player_home", "x": 200, "y": 200})
        a.wait(lambda s: s.get("room_name") == "player_home", "in the house", 40)
        settle(a)
        a.cmd({"cmd": "tp", "room": "farm", "x": x, "y": y + 200})
        a.wait(lambda s: s.get("room_name") == "farm", "on the farm", 40)
        settle(a)
        until(lambda: [i[0] for i in ground(a, "potato")] == [lies[0][0]], f"{a.name} to find the same stack again", 10)
        stand(b, lies[0][1] * 8, lies[0][2] * 8)
        until(lambda: bag(b) + bag(a) == 3, "somebody to pick it up", 15)
        time.sleep(1.5)
        expect_equal((bag(a) + bag(b), ground(a, "potato"), ground(b, "potato")), (3, [], []), "three potatoes, nothing left over")
        for g in (a, b):
            if bag(g):
                g.cmd({"cmd": "bag_take", "item": "potato"})
        until(lambda: bag(a) + bag(b) == 0, "empty bags again", 5)

    # Into the bin: it is in there once and on nobody's ground.
    bin_baselined(session.all)
    info = host.cmd({"cmd": "bin_info"})
    before = host.cmd({"cmd": "bin_value"})["value"]
    for g in (guest, host):
        stand(g, info["x"] * 8 + 16, info["y"] * 8 + 58)
        stand(host if g is guest else guest, x, y + 160)
        g.cmd({"cmd": "give", "item": "potato", "count": 1, "hold": True})
        g.cmd({"cmd": "throw", "up": True})
        until(lambda: play_on(g), "no first-time popup", 5)
        until(lambda: g.cmd({"cmd": "bin_value"})["value"] > before, f"{g.name}'s potato in the bin", 10)
        until(lambda: host.cmd({"cmd": "bin_value"})["value"] == guest.cmd({"cmd": "bin_value"})["value"], "the same for both", 10)
        time.sleep(1.5)
        before = host.cmd({"cmd": "bin_value"})["value"]
        expect_equal((ground(host, "potato"), ground(guest, "potato"), bag(host) + bag(guest)), ([], [], 0), "in the bin and nowhere else")

    # Out of a tree.
    for g in (host, guest):
        stand(host, x, y)
        stand(guest, x, y)
        tx, ty, _ = targets(host)[0][0]
        for w in session.all:
            stand(w, x, y + 200)
            w.cmd({"cmd": "items_clear"})
        g.cmd({"cmd": "shake", "x": tx, "y": ty})
        until(lambda: all(len(w.cmd({"cmd": "items_near"})["items"]) == 1 for w in session.all), "something out of the tree for both", 5)
        time.sleep(1)
        got = [[i["gid"] for i in w.cmd({"cmd": "items_near"})["items"]] for w in session.all]
        expect(got[0] == got[1] and len(got[0]) == 1 and got[0][0], f"what {g.name} shook out lies there for both ({got})")
    for g in session.all:
        expect(not g.state()["tick_errors"], f"no errors on {g.name}")
