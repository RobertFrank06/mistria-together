"""The farmhand puts something into a chest, or takes something out, in the moment the host
breaks it (a slow connection): nothing is lost and nothing is there twice."""
import os

from gametest import expect_equal, settle, until

NAME = "chest_put_while_broken"
TAGS = ("items", "sync")
PLAYERS = 2
SETUP = "farm"
FPS = 60


def everywhere(session):
    ground = session.host.cmd({"cmd": "items_near"})["items"]
    return sum(i["n"] for i in ground if i["item"] == "turnip") + sum(g.cmd({"cmd": "bag_count", "item": "turnip"})["n"] for g in session.all)


def run(session):
    os.environ["MT_RIG_LAG"] = "0.3,0,0"
    try:
        session.connect()
    finally:
        del os.environ["MT_RIG_LAG"]
    host, guest = session.all
    for g in session.all:
        g.cmd({"cmd": "tp", "room": "farm", "x": 800, "y": 800})
    for g in session.all:
        settle(g)
    for put, take in ((3, 0), (0, 2)):
        before = everywhere(session)
        at = host.cmd({"cmd": "twin_chest"})
        spot = {"x": at["x"], "y": at["y"]}
        host.cmd({"cmd": "twin_add", **spot, "count": 4})
        until(lambda: guest.cmd({"cmd": "ring_count", **spot, "item": "turnip"})["count"] == 4, "the chest at the farmhand", 10)
        guest.cmd({"cmd": "chest_open", **spot})
        until(lambda: guest.cmd({"cmd": "chest_state"})["menu"], "the chest to open", 10)
        if put:
            guest.cmd({"cmd": "twin_add", **spot, "count": put})
        else:
            guest.cmd({"cmd": "chest_take", **spot, "item": "turnip", "count": take})
        host.cmd({"cmd": "erase", **spot})
        until(lambda: not guest.cmd({"cmd": "object_at", **spot})["object"], "the chest to be gone for both", 10)
        until(lambda: everywhere(session) == before + 4 + put, f"every turnip once ({before} + {4 + put})", 8)
        settle(guest)
        expect_equal(everywhere(session), before + 4 + put, "and it stays so")
