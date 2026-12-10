"""Monsters are each player's own (MECHANICS.md, Mines: Gap, known). A
monster on the host's floor is not in the farmhand's game on the same floor;
neither are its drops, which come from killing it."""
import time

from gametest import expect
from gametest.scenarios._mines import enter

NAME = "monsters_personal"
TAGS = ("mines",)
PLAYERS = 2
SETUP = "farm"
C = {"cmd": "pet_monsters"}


def run(session):
    session.connect()
    enter(session, [1, 1])
    host, guest = session.host, session.guests[0]
    h0, f0 = host.cmd(C)["monsters"], guest.cmd(C)["monsters"]
    host.cmd({"cmd": "pet_monsters", "spawn": 0})
    time.sleep(3)  # "nothing must happen" window on the farmhand
    h1, f1 = host.cmd(C)["monsters"], guest.cmd(C)["monsters"]
    print(f"    monsters host {h0} -> {h1}, farmhand {f0} -> {f1}")
    expect(h1 == h0 + 1, "the host's game has the new monster")
    expect(f1 == f0, "the farmhand's game does not")
