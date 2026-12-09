"""Nothing on screen says how to reach the Multiplayer panel. The first time
a player is in the world and online, a notice names the key (once per game
process, not at every reconnect)."""
import time

from gametest import expect, until

NAME = "menu_key_hint"
TAGS = ("menu",)
PLAYERS = 2
SETUP = "farm"
FRESH = True

HINT = "F9 opens the Multiplayer panel"


def run(session):
    session.connect()
    for g in session.all:
        until(lambda g=g: HINT in g.log(), f"{g.name} is told which key opens the panel", 20)
    time.sleep(3)  # nothing must happen: the hint is not repeated
    for g in session.all:
        expect(g.log().count(HINT) == 1, f"{g.name} sees the hint once")
