"""Mist Sight is a perk: each morning a player who has it gets a mist spot
of their own (`MIST_SIGHT_ACTIVE_INDEX`, drawn only in their game). A
farmhand with the perk gets theirs; the host's game is not affected."""
from gametest import expect, settle
from gametest.scenarios._night import cal, finish_night, go_home

NAME = "mist_sight_personal"
TAGS = ("progress",)
PLAYERS = 2
SETUP = "farm"


def run(session):
    session.connect()
    host, guest = session.host, session.guests[0]
    guest.cmd({"cmd": "mist_sight", "perk": True})
    go_home(session.all)
    c0 = cal(host)
    for g in session.all:
        g.cmd({"cmd": "bed", "action": "sleep"})
    finish_night(session.all, c0)
    for g in session.all:
        settle(g, 60)
    f, h = guest.cmd({"cmd": "mist_sight"}), host.cmd({"cmd": "mist_sight"})
    print(f"    farmhand {f}, host {h}")
    expect(f["perk"] and f["index"] is not None, "the farmhand has a mist spot this morning")
    expect(not h["perk"] and h["index"] is None, "the host without the perk has none")
