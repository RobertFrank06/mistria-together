"""X43: a guest that sends an animal to the daycare, or takes it back, moves
it on the host too (and the menu is open to guests)."""
import time

from gametest import animals_ready, expect, until

NAME = "daycare_guest_send"
TAGS = ("progress",)
PLAYERS = 2
SETUP = "farm"


def count(g):
    c = g.cmd({"cmd": "daycare_count"})
    return {"daycare": c["daycare"], "coops": c["coops"]}


def run(session):
    host, guest = session.host, session.guests[0]
    host.cmd({"cmd": "animal_add"})
    session.connect()
    until(lambda: count(guest) == {"daycare": 0, "coops": 1}, "the guest has the host's chicken in the coop", 30)
    animals_ready(session.all)
    sent = guest.cmd({"cmd": "daycare_send"})
    sent = {"daycare": sent["daycare"], "coops": sent["coops"]}
    expect(sent == {"daycare": 1, "coops": 0}, f"the guest sent it to the daycare ({sent})")
    until(lambda: count(host) == {"daycare": 1, "coops": 0}, "the host's chicken is in the daycare too", 15)
    back = guest.cmd({"cmd": "daycare_back"})
    back = {"daycare": back["daycare"], "coops": back["coops"]}
    expect(back == {"daycare": 0, "coops": 1}, f"the guest took it back ({back})")
    until(lambda: count(host) == {"daycare": 0, "coops": 1}, "the host's chicken is back in the coop", 15)
    guest.cmd({"cmd": "menu_spawn", "name": "daycare"})
    time.sleep(2)
    expect(guest.cmd({"cmd": "menu_is_open", "name": "daycare"})["open"], "the daycare menu stays open on a guest")
    # And the host's own move reaches the guest live.
    host.cmd({"cmd": "daycare_send"})
    until(lambda: count(guest) == {"daycare": 1, "coops": 0}, "the guest sees the host's daycare move", 15)
