"""An apiary that has produced asks for an item; giving it drops the reward.
The farmhand gives it: the host sees the request gone (it cannot be given a
second time), and one reward lies on the ground for both players."""
import time

from gametest import expect, expect_equal, until

NAME = "factory_collect_farmhand"
TAGS = ("sync", "items")
PLAYERS = 2
SETUP = "farm"


def request(g, x, y):
    return g.cmd({"cmd": "factory_get", "x": x, "y": y})["request"]


def rewards(g, item):
    return [i for i in g.cmd({"cmd": "items_near"})["items"] if i["item"] == item]


def run(session):
    session.connect()
    host, guest = session.host, session.guests[0]
    at = host.cmd({"cmd": "place_free", "object": "apiary"})
    x, y = at["x"], at["y"]
    until(lambda: request(guest, x, y) == "", "the farmhand to have the apiary", 15)
    want = host.cmd({"cmd": "factory_ready", "x": x, "y": y})["request"]
    until(lambda: request(guest, x, y) == want, f"the farmhand to see the request ({want})", 15)
    got = guest.cmd({"cmd": "factory_give", "x": x, "y": y})
    expect(got["given"], f"the farmhand gave the apiary its {want}")
    reward = got["reward"]
    until(lambda: request(host, x, y) == "", "the host to see the request fulfilled", 15)
    expect(not host.cmd({"cmd": "factory_give", "x": x, "y": y})["given"],
           "the host cannot fulfil it a second time")
    until(lambda: len(rewards(host, reward)) >= 1, f"the host to see the {reward}", 15)
    time.sleep(3)
    h, g = len(rewards(host, reward)), len(rewards(guest, reward))
    print(f"    {reward} on the ground: host {h}, farmhand {g}")
    expect_equal((h, g), (1, 1), "one reward, seen by both")
