"""Monsters on a shared mine floor: a kill counts for everyone (MECHANICS.md,
Mines; decision 5). Both games build the floor from the host's seed, so they
hold the same monsters in the same order; when one player kills one, the
other game removes that monster (`mk`) without its drops: the drops belong to
who killed it."""
import time

from gametest import expect, expect_equal, until
from gametest.scenarios._mines import enter

NAME = "monsters_shared"
TAGS = ("mines",)
PLAYERS = 2
SETUP = "farm"
C = {"cmd": "pet_monsters"}


def count(g):
    return g.cmd(C)["monsters"]


def run(session):
    session.connect()
    enter(session, [1, 1])
    host, guest = session.host, session.guests[0]
    h0, f0 = count(host), count(guest)
    print(f"    monsters on floor 1: host {h0}, farmhand {f0}")
    expect(h0 >= 2, "the floor has two monsters, one for each player to kill (retry if the day's floor 1 has fewer)")
    expect_equal(f0, h0, "both games built the same monsters")
    k = host.cmd({"cmd": "monster_kill"})
    expect(k["killed"], "the host killed a monster")
    until(lambda: count(guest) == f0 - 1, "the farmhand's copy of that monster to go", 10)
    expect_equal(count(host), h0 - 1, "the host's own count dropped by one")
    # And the other way round.
    guest.cmd({"cmd": "monster_kill"})
    until(lambda: count(host) == h0 - 2, "the host's copy of the farmhand's kill to go", 10)
    time.sleep(2)
    expect_equal(count(guest), f0 - 2, "no kill came back to the farmhand twice")
