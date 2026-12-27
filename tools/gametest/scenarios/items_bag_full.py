"""A farmhand with one free bag slot walks over two different items: the one
that does not fit stays on the ground for everybody."""
import time

from gametest import expect_equal, until

NAME = "items_bag_full"
TAGS = ("items",)
PLAYERS = 2
SETUP = "farm"


def kinds(g):
    return sorted(i["item"] for i in g.cmd({"cmd": "items_near"})["items"])


def run(session):
    session.connect()
    host, guest = session.host, session.guests[0]
    guest.cmd({"cmd": "bag_fill", "free": 1})
    host.cmd({"cmd": "drop"})
    host.cmd({"cmd": "drop", "item": "potato"})
    until(lambda: len(kinds(host)) == 2 and len(kinds(guest)) == 2, "both items to lie there for both")
    time.sleep(2)
    item = guest.cmd({"cmd": "items_near"})["items"][0]
    guest.cmd({"cmd": "pos", "x": item["x"], "y": item["y"]})
    until(lambda: len(kinds(guest)) == 1, "the farmhand to take one", 10)
    time.sleep(3)
    expect_equal(len(kinds(guest)), 1, "the other lies on the farmhand's ground")
    expect_equal(kinds(host), kinds(guest), "and on the host's")
