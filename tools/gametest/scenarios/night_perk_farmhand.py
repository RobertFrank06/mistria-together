"""Night perks on the shared animals: Close Bond gives a petted and fed
animal 2 more heart points in the night (Stable.gml:348, `ARI.perk_value`).
The host's game runs the night for the shared farm, so today only the
host's perks count. The proposed rule (docs/MECHANICS.md decision 10, not
decided yet) is to count a perk if any player of the farm has it. A first
night without the perk gives the chicken's usual gain; in the second only
the farmhand has Close Bond: under the proposed rule the gain is 2 higher.
Fails today, as expected (TODO.md section 1, "Night perks only count for
the host")."""
from gametest import expect, expect_equal, until
from gametest.scenarios.animal_products import night

NAME = "night_perk_farmhand"
TAGS = ("animals", "night")
PLAYERS = 2
SETUP = "farm"


def hp(g):
    return g.cmd({"cmd": "animals"})["animals"][0]["hp"]


def run(session):
    session.connect()
    host, guest = session.host, session.guests[0]
    host.cmd({"cmd": "animal_add"})
    night(session)
    until(lambda: guest.cmd({"cmd": "animals"})["count"] >= 1, "the farmhand to have the chicken", 15)
    for g in session.all:
        g.cmd({"cmd": "animal_ready"})
    h0 = hp(host)
    night(session)
    h1 = hp(host)
    base = h1 - h0
    print(f"    a night without the perk: {h0} -> {h1} (+{base})")
    expect(guest.cmd({"cmd": "perk", "name": "close_bond"})["active"], "the farmhand has Close Bond")
    for g in session.all:
        g.cmd({"cmd": "animal_ready"})
    night(session)
    h2 = hp(host)
    print(f"    a night with the farmhand's Close Bond: {h1} -> {h2} (+{h2 - h1})")
    expect_equal(hp(guest), h2, "the farmhand has the host's heart points")
    # Control: the same night with the host's Close Bond, to show the chicken
    # counts as petted and fed (`is_happy`) in this setup.
    expect(host.cmd({"cmd": "perk", "name": "close_bond"})["active"], "the host has Close Bond")
    for g in session.all:
        g.cmd({"cmd": "animal_ready"})
    night(session)
    h3 = hp(host)
    print(f"    a night with the host's Close Bond too: {h2} -> {h3} (+{h3 - h2})")
    expect(h3 - h2 >= base + 2, "the host's Close Bond counts (the control)")
    expect_equal(h2 - h1, base + 2, "the farmhand's Close Bond counted for the shared chicken")
