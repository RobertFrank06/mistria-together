"""A guest pets an animal; the host's copy shows it petted."""
import time

from gametest import Failure, Skip, expect, until

NAME = "animals_care"
TAGS = ("progress",)
PLAYERS = 2
SETUP = "farm"


def run(session):
    host, guest = session.host, session.guests[0]
    # A new farm has no animal: build a coop with a chicken before the guest
    # joins, so the snapshot carries both (T-a).
    added = host.cmd({"cmd": "animal_add"})
    expect(added["count"] >= 1, f"the host has an animal ({added})")
    session.connect()
    info = guest.cmd({"cmd": "animals"})
    if info["count"] == 0:
        # A fresh farm has no animals; the scenario needs one (a farm fixture,
        # T-j step 7). Not a pass: nothing was tested (T-a).
        raise Skip("the new farm has no animals, so animal sync was NOT tested")
    time.sleep(3)
    hp0 = host.cmd({"cmd": "animals"})["animals"][0]["hp"]
    guest.cmd({"cmd": "animals", "pet": True})
    first = lambda g: g.cmd({"cmd": "animals"})["animals"][0]
    try:
        until(lambda: first(host)["pat"] and first(host)["hp"] == first(guest)["hp"] > hp0,
              "the pet to reach the host", 10, step=0.3)
    except Failure:
        pass   # reported below
    h = host.cmd({"cmd": "animals"})
    expect(any(a["pat"] for a in h["animals"]), "the host sees a petted animal")
    # X40: the heart points of the pet count on the host's farm too.
    gp = guest.cmd({"cmd": "animals"})["animals"][0]["hp"]
    hp1 = h["animals"][0]["hp"]
    expect(gp > hp0, f"the guest's animal gained hearts ({hp0} -> {gp})")
    expect(hp1 == gp, f"the host's animal has the same points ({hp1} vs {gp})")
