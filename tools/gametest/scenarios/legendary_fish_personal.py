"""Each legendary fish can be caught once per player
(`ARI.legendary_fish_caught`, in the player's own save): the farmhand's catch
does not use up the host's, and it is still recorded after a night."""
from gametest import expect, settle
from gametest.scenarios._night import cal, finish_night, go_home

NAME = "legendary_fish_personal"
TAGS = ("progress",)
PLAYERS = 2
SETUP = "farm"
L = {"cmd": "legendary", "season": 0}


def run(session):
    session.connect()
    host, guest = session.host, session.guests[0]
    guest.cmd({**L, "catch": True})
    go_home(session.all)
    c0 = cal(host)
    for g in session.all:
        g.cmd({"cmd": "bed", "action": "sleep"})
    finish_night(session.all, c0)
    for g in session.all:
        settle(g, 60)
    expect(guest.cmd(L)["caught"], "the farmhand's catch is still recorded the next morning")
    expect(not host.cmd(L)["caught"], "the host can still catch the spring legendary")
