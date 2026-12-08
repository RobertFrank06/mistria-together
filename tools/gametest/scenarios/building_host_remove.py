"""X54: a building the host removes is gone for the guest at once, not only after
the next morning's snapshot; until then the guest could walk in and take the
chest contents the host's removal already dropped outside (a duplicate)."""
import time

from gametest import expect, until

NAME = "building_host_remove"
TAGS = ("sync", "items")
PLAYERS = 2
SETUP = "farm"


def run(session):
    host, guest = session.host, session.guests[0]
    host.cmd({"cmd": "animal_add"})
    session.connect()
    time.sleep(3)
    until(lambda: len(guest.cmd({"cmd": "coops"})["dyns"]) == 1, "the guest has the host's coop", 30)
    host.cmd({"cmd": "building_remove"})
    expect(len(host.cmd({"cmd": "coops"})["dyns"]) == 0, "the host removed its coop")
    until(lambda: len(guest.cmd({"cmd": "coops"})["dyns"]) == 0,
          "the guest's coop is gone without waiting for the morning", 15)
