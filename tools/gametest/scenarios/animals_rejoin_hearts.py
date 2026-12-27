"""The farmhand is away while the host pets the animal. When it is back, the
animal's heart points are the host's: not counted a second time."""
import time

from gametest import expect, expect_equal, until

NAME = "animals_rejoin_hearts"
TAGS = ("animals", "farmhand")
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
    guest.cmd({"cmd": "session_off"})
    host.wait(lambda s: len(s.get("peers", [])) == 0, "guest gone", 20)
    host.cmd({"cmd": "animals", "pet": True})
    petted = first(host)["hp"]
    expect(petted > before, f"the pet earned points ({before} -> {petted})")
    guest.cmd({"cmd": "hold_apply", "on": True})
    guest.cmd({"cmd": "session_join", "addr": "127.0.0.1"})
    guest.wait(lambda s: s.get("online"), "guest online", 40)
    time.sleep(3)
    guest.cmd({"cmd": "hold_apply", "on": False})
    until(lambda: first(guest)["pat"], "the host's world to be back", 40)
    time.sleep(4)
    expect_equal((first(host)["hp"], first(guest)["hp"]), (petted, petted), "the points are counted once in both games")
