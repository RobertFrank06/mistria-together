"""What the animals' night brings (Ranching experience for a pair and for hearts, the coat
of a newborn) goes to every player online, the same as the host gets."""
from gametest import expect, expect_equal, until
from gametest.scenarios.breeding_farmhand import night

NAME = "ranch_night_everyone"
TAGS = ("animals", "night")
PLAYERS = 2
SETUP = "farm"


def xp(g):
    return g.cmd({"cmd": "xp", "skill": "ranching"})["xp"]


def run(session):
    session.connect()
    host, guest = session.host, session.guests[0]
    host.cmd({"cmd": "animal_add"})
    host.cmd({"cmd": "animal_rooster"})
    night(session)
    for g in session.all:
        g.cmd({"cmd": "animal_ready"})
    guest.cmd({"cmd": "animal_pair"})
    until(lambda: host.cmd({"cmd": "breeding"}) == guest.cmd({"cmd": "breeding"}), "the treats in both games", 10)
    h0, g0 = xp(host), xp(guest)
    night(session)
    expect(xp(host) > h0, f"the pair gives the host experience ({h0} -> {xp(host)})")
    until(lambda: xp(guest) - g0 == xp(host) - h0, "as much for the farmhand", 10)
    # Tonight the egg hatches. The farmhand has never seen a chicken of any coat.
    host.cmd({"cmd": "eggs_ready"})
    for coat in guest.cmd({"cmd": "ranch_unlocks"})["chicken"]:
        for g in session.all:
            g.cmd({"cmd": "ranch_unlocks", "forget": coat})
    n = host.cmd({"cmd": "animals"})["count"]
    night(session)
    expect_equal(host.cmd({"cmd": "animals"})["count"], n + 1, "a chick was born")
    h = sorted(host.cmd({"cmd": "ranch_unlocks"})["chicken"])
    expect(len(h) == 1, f"the host has its coat ({h})")
    until(lambda: sorted(guest.cmd({"cmd": "ranch_unlocks"})["chicken"]) == h, "the farmhand to have the same coat", 10)
    for g in session.all:
        expect(not g.state()["tick_errors"], f"no errors on {g.name}")
