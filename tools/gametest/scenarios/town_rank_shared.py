"""One town rank for the farm (DESIGN.md section 3, the default). The host's
rank reaches the farmhand during the day; at night the farmhand's museum
renown goes to the host, and the shipping bin, which every game sells, is
counted once. Both end the night with the same rank."""
import math
import time

from gametest import expect, expect_equal, settle, until
from gametest.scenarios._night import cal, finish_night, go_home

NAME = "town_rank_shared"
TAGS = ("progress", "farmhand")
PLAYERS = 2
SETUP = "farm"
C = {"cmd": "renown"}


def run(session):
    session.connect()
    host, guest = session.host, session.guests[0]
    expect(not host.cmd(C)["separate"], "town rank is shared by default")
    host.cmd({"cmd": "renown", "level": 10})
    until(lambda: guest.cmd(C)["effective"] == host.cmd(C)["effective"], "the farmhand has the host's rank", 15)
    expect(guest.cmd(C)["raised"] > 0, "the farmhand was raised the game's way")
    guest.cmd({"cmd": "renown", "museum": True})
    host.cmd({"cmd": "bin_put", "count": 100})
    until(lambda: guest.cmd({"cmd": "bin_value"})["value"] == host.cmd({"cmd": "bin_value"})["value"] > 0,
          "both games have the bin", 15)
    bin_renown = math.ceil(host.cmd({"cmd": "bin_value"})["value"] * 0.01)
    h0, g0 = host.cmd(C), guest.cmd(C)
    print(f"    before the night: host {h0}, farmhand {g0}, bin renown {bin_renown}")
    expect_equal(g0["effective"], h0["effective"] + 5, "the farmhand's donation waits for the night")
    go_home(session.all)
    c0 = cal(host)
    for g in session.all:
        g.cmd({"cmd": "bed", "action": "sleep"})
    finish_night(session.all, c0)
    for g in session.all:
        settle(g)
    want = h0["effective"] + 5 + bin_renown
    try:
        until(lambda: host.cmd(C)["renown"] == want and guest.cmd(C)["renown"] == want, "both reach the farm's rank", 20)
    finally:
        print(f"    want {want}: host {host.cmd(C)}, farmhand {guest.cmd(C)}")
    time.sleep(2)   # nothing more may arrive: a second count would show here
    h, f = host.cmd(C), guest.cmd(C)
    print(f"    after the night: host {h}, farmhand {f}")
    expect_equal(h["renown"], want, "the host has its rank, the bin once and the farmhand's donation")
    expect_equal(f["renown"], want, "the farmhand has the same rank")
