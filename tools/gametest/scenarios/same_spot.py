"""Two players on exactly the same spot (as after entering a house together):
each sees their own character in front of the other."""
from gametest import settle, teleport, until

NAME = "same_spot"
TAGS = ("sync",)
PLAYERS = 2
SETUP = "farm"
L = {"cmd": "lying"}


def run(session):
    session.connect()
    teleport(session.all, "farm", 800, 800)
    for g in session.all:
        settle(g)
    for g in session.all:
        until(lambda: any((o["x"], o["y"]) == (800, 800) and o["depth"] > o["own"] for o in g.cmd(L)["others"]),
              f"{g.name} to see itself in front of the other on the same spot", 10)     # a larger depth is further back
