"""Monsters of a shared mine floor go on when the session ends there: those that the other
game ran are this player's again. Before that: a lava cat that a player turns to stone is
stone though the other game runs it, and stays stone when the other hits it."""
from gametest import expect, settle, until
from gametest.scenarios._mines import enter
from gametest.scenarios.monsters_special import only
from gametest.scenarios.monsters_together import monsters

NAME = "monsters_after_drop"
TAGS = ("mines",)
PLAYERS = 2
FPS = 60     # what a player holds is counted in frames
SETUP = "farm"
STONE = 6


def run(session):
    session.connect()
    host, guest = session.host, session.guests[0]
    enter(session, [2, 2])
    for g in session.all:
        settle(g, 30)
        g.cmd({"cmd": "arena", "heal": True})
    only(session, "cat")

    def cat(g):
        m = list(monsters(g)[1].values())
        return m[0] if m else {}

    until(lambda: cat(host) and cat(guest) and cat(host)["rest"] != cat(guest)["rest"], "one game to run it", 20)
    for g in session.all:
        settle(g, 30)       # a window for a new item: nothing moves then
    still = next(x for x in session.all if cat(x)["rest"])
    still.cmd({"cmd": "monsters", "state": cat(still)["i"], "n": STONE})
    until(lambda: cat(still)["state"] == STONE and not cat(still)["rest"], f"{still.name} turns it to stone", 3)
    other = next(x for x in session.all if x is not still)
    until(lambda: cat(other)["rest"], "the other game lets it go", 5)
    other.cmd({"cmd": "monsters", "hit": cat(other)["i"], "d": 1})
    until(lambda: not cat(other)["rest"], f"{other.name}'s blow takes it over", 3)
    expect(cat(other)["state"] == STONE, "it is still stone")

    # The guest runs it, then the session ends for the host.
    guest.cmd({"cmd": "monsters", "hit": cat(guest)["i"], "d": 1})
    until(lambda: cat(host)["rest"], "the farmhand to run it", 5)
    host.cmd({"cmd": "session_off"})
    until(lambda: not host.state()["online"], "the session to end", 15)
    until(lambda: not cat(host)["rest"], "it to move by itself again", 5)
    expect(not host.state()["tick_errors"], "no errors")
