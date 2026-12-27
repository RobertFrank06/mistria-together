"""Apiaries and other factories open the storage menu like a chest: one player at a
time, or what the second puts in goes into an object that is no longer there."""
import time

from gametest import expect, until

NAME = "feeder_one_at_a_time"
TAGS = ("items",)
PLAYERS = 2
SETUP = "farm"


def items(g):
    return g.cmd({"cmd": "chest_state"})


def run(session):
    session.connect()
    host, guest = session.host, session.guests[0]
    at = host.cmd({"cmd": "place_free", "object": "apiary"})
    x, y = at["x"], at["y"]
    until(lambda: guest.cmd({"cmd": "chest_count", "x": x, "y": y})["count"] == 0, "the farmhand to have the apiary", 20)
    host.cmd({"cmd": "chest_open", "x": x, "y": y})
    until(lambda: items(host)["menu"], "the host's menu", 15)
    guest.cmd({"cmd": "chest_open", "x": x, "y": y})
    time.sleep(3)
    expect(not items(guest)["menu"], "the farmhand has to wait")
    host.cmd({"cmd": "chest_close"})
    until(lambda: not items(host)["locks"], "the host gives it back", 15)
    guest.cmd({"cmd": "chest_open", "x": x, "y": y})
    until(lambda: items(guest)["menu"], "then the farmhand can open it", 15)
