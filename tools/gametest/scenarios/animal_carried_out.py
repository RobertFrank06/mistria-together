"""The farmhand carries the animal out of its coop and puts it down: the host
has it outside too (its night decides about the heart points)."""
import time

from gametest import expect_equal
from gametest.scenarios.animals_outside_shared import outside, wait_outside

NAME = "animal_carried_out"
TAGS = ("animals",)
PLAYERS = 2
SETUP = "farm"


def run(session):
    host, guest = session.host, session.guests[0]
    host.cmd({"cmd": "animal_add"})
    session.connect()
    time.sleep(3)
    expect_equal((outside(host), outside(guest)), (0, 0), "it starts at home for both")
    for step in ("up", "out"):
        guest.cmd({"cmd": "animal_carry", "step": step})
        time.sleep(2)
    guest.cmd({"cmd": "animal_carry", "step": "down"})
    expect_equal(wait_outside(host, 1), 1, "outside for the host as well")
