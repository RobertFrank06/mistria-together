"""X46: an animal a guest moves to another building moves on the host too (dc)."""
from gametest import animals_ready, expect, until

NAME = "animal_move_guest"
TAGS = ("progress",)
PLAYERS = 2
SETUP = "farm"


def run(session):
    host, guest = session.host, session.guests[0]
    host.cmd({"cmd": "animal_add"})
    host.cmd({"cmd": "animal_add"})
    session.connect()
    until(lambda: guest.cmd({"cmd": "daycare_count"})["coops"] == 2, "the guest has both chickens", 30)
    animals_ready(session.all)
    moved = guest.cmd({"cmd": "animal_move"})
    expect(moved["to"] is not None, f"the guest moved a chicken ({moved})")
    until(lambda: host.cmd({"cmd": "animal_where", "idx": moved["idx"]})["where"] == moved["to"],
          "the host's chicken is in the same building", 15)
