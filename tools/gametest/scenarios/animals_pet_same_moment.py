"""Both players pet the same animal before either hears of it: one pet's worth
of heart points in both games."""
import time

from gametest import expect, expect_equal

NAME = "animals_pet_same_moment"
TAGS = ("animals",)
PLAYERS = 2
SETUP = "farm"


def first(g):
    return g.cmd({"cmd": "animals"})["animals"][0]


def run(session):
    host, guest = session.host, session.guests[0]
    host.cmd({"cmd": "animal_add"})
    session.connect()
    time.sleep(3)
    before = first(host)["hp"]
    host.cmd({"cmd": "animals", "pet": True})
    guest.cmd({"cmd": "animals", "pet": True})
    one = max(first(host)["hp"], 0)
    expect(one > before, f"a pet earns points ({before} -> {one})")
    time.sleep(4)
    expect_equal(first(host)["hp"], first(guest)["hp"], "the same points for both")
    expect_equal(first(host)["hp"], one, "one pet's worth")
