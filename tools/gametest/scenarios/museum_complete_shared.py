"""Completing the museum: the `complete_the_museum` quest and the museum
achievements read the museum itself (`Requirement.CompletedMuseum`,
Requirements.gml:632: every museum item in `MUSEUM_PROGRESS`), and the
museum is shared. The host has all but one item; the farmhand joins and
donates the last: the museum must be complete in both games, and stay so
after a night (docs/MECHANICS.md, "Museum complete")."""
from gametest import expect, expect_equal, until
from gametest.scenarios._night import cal, finish_night, go_home

NAME = "museum_complete_shared"
TAGS = ("progress",)
PLAYERS = 2
SETUP = "farm"


def done(g):
    return g.cmd({"cmd": "museum_done"})


def run(session):
    host, guest = session.host, session.guests[0]
    left = host.cmd({"cmd": "museum_fill", "leave": 1})["left"]
    expect_equal(left, 1, "the host's museum lacks one item")
    expect(not done(host)["done"], "the host's museum is not complete yet")
    session.connect()
    until(lambda: done(guest)["missing"] == 1, "the farmhand to have the host's museum", 30)
    d = guest.cmd({"cmd": "donate"})
    print(f"    the farmhand donates the last item: {d['item']}")
    until(lambda: done(guest)["done"], "the farmhand's museum to be complete", 10)
    until(lambda: done(host)["done"], "the host's museum to be complete", 15)
    expect(True, "the museum is complete in both games")
    go_home(session.all)
    c0 = cal(host)
    for g in session.all:
        g.cmd({"cmd": "bed", "action": "sleep"})
    finish_night(session.all, c0)
    expect(done(host)["done"] and done(guest)["done"], "still complete for both after the night")
