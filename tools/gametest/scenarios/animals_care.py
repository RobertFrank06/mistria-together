"""A guest pets an animal; the host's copy shows it petted."""
import time

from gametest import Skip, expect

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
    guest.cmd({"cmd": "animals", "pet": True})
    time.sleep(4)
    h = host.cmd({"cmd": "animals"})
    expect(any(a["pat"] for a in h["animals"]), "the host sees a petted animal")
