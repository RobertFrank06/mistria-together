"""The Animal Sprite Statue (wiki: Animal Sprite Statue) sits on a base built
into large coops and barns; with essence in it, every animal there counts as
petted each morning and one charge is used. The farmhand puts the statue in
the host's large coop: the host sees it, the host's night pets the chicken
and uses one charge, and both players wake to the same charge and a petted
chicken."""
import time

from gametest import expect, expect_equal, settle, until
from gametest.scenarios.animal_products import night
from gametest.scenarios.parked_items_overnight import enter

NAME = "animal_statue_shared"
TAGS = ("animals", "sync")
PLAYERS = 2
SETUP = "farm"


def charge(g, dyn):
    return g.cmd({"cmd": "ocarina_get", "dyn": dyn})["supply"]


def run(session):
    session.connect()
    host, guest = session.host, session.guests[0]
    dyn = host.cmd({"cmd": "animal_add", "building": "large_coop"})["dyn"]
    # The farmhand gets the coop and its chicken with the morning snapshot.
    night(session)
    enter(guest, dyn)
    settle(guest, 30)
    guest.cmd({"cmd": "ocarina_place", "essence": 3})
    expect_equal(charge(guest, dyn), 3, "the farmhand's statue holds 3 charges")
    until(lambda: charge(host, dyn) == 3, "the host to see the statue and its charge", 20)
    guest.cmd({"cmd": "tp", "room": "farm", "x": 800, "y": 800})
    time.sleep(2)
    night(session)
    h, g = charge(host, dyn), charge(guest, dyn)
    print(f"    after the night: host charge {h}, farmhand charge {g}")
    expect_equal(h, 2, "the host's night used one charge")
    expect_equal(g, h, "the farmhand has the same charge")
    for who in (host, guest):
        pats = [a["pat"] for a in who.cmd({"cmd": "animals"})["animals"]]
        expect(pats and all(pats), f"{who.name}: the chicken counts as petted ({pats})")
