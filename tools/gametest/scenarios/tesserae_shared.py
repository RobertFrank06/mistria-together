"""A Tesserae Tree on the shared farm drops 10 coins (10 gold each) when
shaken, every 3 days. The farmhand shakes it: the host sees it reset and
cannot shake it again, and 10 coins lie on the ground for both. Then both
shake a ready tree at the same moment: still only 10 coins should come out
(docs/MECHANICS.md, "Tesserae Tree")."""
import time

from gametest import expect, expect_equal, until

NAME = "tesserae_shared"
TAGS = ("sync", "items")
PLAYERS = 2
SETUP = "farm"


def tree(g, x, y, **kw):
    return g.cmd({"cmd": "tesserae", "x": x, "y": y, **kw})


def coins(g):
    return len([i for i in g.cmd({"cmd": "items_near"})["items"] if i["item"] == "tree_coin"])


def run(session):
    session.connect()
    host, guest = session.host, session.guests[0]
    at = host.cmd({"cmd": "place_free", "object": "tesserae_tree"})
    x, y = at["x"], at["y"]
    until(lambda: guest.cmd({"cmd": "object_at", "x": x, "y": y})["object"] == "tesserae_tree",
          "the farmhand to have the tree", 15)
    tree(host, x, y, grow=True)
    until(lambda: tree(guest, x, y)["ready"], "the farmhand to see the tree ready", 15)
    s = tree(guest, x, y, shake=True)
    expect(s["shook"], f"the farmhand shook the tree ({s})")
    until(lambda: not tree(host, x, y)["ready"], "the host to see the tree used", 15)
    h = tree(host, x, y, shake=True)
    expect(not h["shook"], f"the host cannot shake it again the same day ({h})")
    until(lambda: coins(host) >= 9, "the host to see the coins", 15)   # one may be drawn in at once
    time.sleep(3)
    for g in (host, guest):
        cs = [i for i in g.cmd({"cmd": "items_near"})["items"] if i["item"] == "tree_coin"]
        far = max((((i["x"] - x * 8) ** 2 + (i["y"] - y * 8) ** 2) ** 0.5 for i in cs), default=0)
        print(f"    {g.name}: {len(cs)} coins, {sum(1 for i in cs if not i['gid'])} untagged, farthest {far:.0f} px from the tree cell")
    # A player near the tree is pulled a coin by the game itself (a magnet from
    # 50 px; the coins scatter about 40 px): that coin is collected, so the count
    # on the ground is 9 or 10. What matters is that both games see the same coins
    # and none is doubled.
    n = (coins(host), coins(guest))
    expect(n[0] == n[1] and 9 <= n[0] <= 10, f"10 coins (9 if one was collected), seen the same by both ({n})")

    # Both shake a ready tree at once.
    host.cmd({"cmd": "items_clear"})
    guest.cmd({"cmd": "items_clear"})
    time.sleep(2)
    tree(host, x, y, grow=True)
    until(lambda: tree(guest, x, y)["ready"], "the farmhand to see it ready again", 15)
    a = tree(host, x, y, shake=True)
    b = tree(guest, x, y, shake=True)
    time.sleep(4)
    n = (coins(host), coins(guest))
    print(f"    both shook: host {a['shook']}, farmhand {b['shook']}; coins host {n[0]}, farmhand {n[1]}")
    expect(n[0] <= 10 and n[1] <= 10, f"no more than 10 coins from one ready tree ({n})")
