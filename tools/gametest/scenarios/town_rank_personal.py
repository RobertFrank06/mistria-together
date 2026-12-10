"""Town rank is personal (MECHANICS.md, Town rank: Gap, a decision for the
maintainer). The host is at rank 40, which opens Crown requests; after a
night together the farmhand's own rank is still where it started."""
from gametest import expect, settle
from gametest.scenarios._night import cal, finish_night, go_home

NAME = "town_rank_personal"
TAGS = ("progress", "farmhand")
PLAYERS = 2
SETUP = "farm"
C = {"cmd": "renown"}


def run(session):
    session.connect()
    host, guest = session.host, session.guests[0]
    f0 = guest.cmd(C)
    host.cmd({"cmd": "renown", "level": 40})
    go_home(session.all)
    c0 = cal(host)
    for g in session.all:
        g.cmd({"cmd": "bed", "action": "sleep"})
    finish_night(session.all, c0)
    for g in session.all:
        settle(g)
    h, f = host.cmd(C), guest.cmd(C)
    print(f"    host {h}, farmhand {f0} -> {f}")
    expect(h["level"] >= 40, "the host keeps rank 40")
    expect(f["level"] == f0["level"] and f["level"] < 40, "the farmhand's rank is their own")
