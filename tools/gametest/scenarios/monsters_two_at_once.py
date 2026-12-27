"""Two monsters of one kind killed in the same frame (a bomb, a wide swing)
are both gone for the other player."""
import time

from gametest import Skip, expect_equal, settle, until
from gametest.scenarios._mines import enter

NAME = "monsters_two_at_once"
TAGS = ("mines",)
PLAYERS = 2
SETUP = "farm"


def count(g):
    return g.cmd({"cmd": "pet_monsters"})["monsters"]


def run(session):
    session.connect()
    host, guest = session.host, session.guests[0]
    for floor in (2, 3, 4, 6, 7, 8):     # 9 is the tenth: the game talks there on the first visit
        enter(session, [floor, floor])
        for g in session.all:
            settle(g, 30)
            g.cmd({"cmd": "arena", "heal": True})
        before = count(host)
        if host.cmd({"cmd": "monster_kill_pair"})["killed"] == 2:
            break
    else:
        raise Skip("no floor with two monsters of one kind today")
    expect_equal(count(host), before - 2, "two fewer for the host")
    try:
        until(lambda: count(guest) == before - 2, "both to go for the farmhand", 10)
    except Exception:
        pass
    expect_equal(count(guest), before - 2, "and for the farmhand")
