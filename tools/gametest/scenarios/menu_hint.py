"""Nothing on screen says how to reach the Multiplayer panel. The first time
a player is in the world and online, a notice says where it is (once per game
process, not at every reconnect)."""
import time

from gametest import expect, until

NAME = "menu_hint"
TAGS = ("menu",)
PLAYERS = 2
SETUP = "farm"
FRESH = True

HINT = "open the journal, then Multiplayer"


def run(session):
    session.connect()
    for g in session.all:
        until(lambda g=g: HINT in g.log(), f"{g.name} is told where the panel is", 20)
    time.sleep(3)  # nothing must happen: the hint is not repeated
    for g in session.all:
        expect(g.log().count(HINT) == 1, f"{g.name} sees the hint once")
