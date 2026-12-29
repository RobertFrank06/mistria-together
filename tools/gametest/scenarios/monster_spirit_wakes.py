"""A flame spirit handed to the other player while it teleports (its picture stands still
then) moves again when it comes back. It stood still for good, and after two seconds of
that the game itself crashed (a division by its shot rate, which is 0)."""
import time

from gametest import Failure, expect, settle, until
from gametest.scenarios._mines import enter
from gametest.scenarios.monsters_special import monsters, only, play_on

NAME = "monster_spirit_wakes"
TAGS = ("mines",)
PLAYERS = 2
FPS = 60     # a spirit's picture keeps real time: at a faster game it winds up too long, and the game crashes
SETUP = "farm"
TELEPORT = 1


def run(session):
    session.connect()
    host, guest = session.all
    enter(session, [2, 2])
    for g in session.all:
        settle(g, 30)
    me = {g: g.cmd({"cmd": "monsters"})["me"] for g in session.all}
    caught = 0
    for _ in range(6):
        for g in session.all:
            play_on(g)
        only(session, "spirit", 70)
        end = time.monotonic() + 15
        keeper = None
        while time.monotonic() < end and keeper is None:
            for g in session.all:
                g.cmd({"cmd": "arena", "heal": True})
                m = monsters(g).get(0)
                if m and m["ow"] == me[g] and not m["rest"] and m["state"] == TELEPORT and m["speed"] == 0:
                    keeper = g
                    g.cmd({"cmd": "menu_open"})
                    break
        if keeper is None:
            continue
        other = guest if keeper is host else host
        try:
            until(lambda: monsters(other)[0]["ow"] == me[other], "the other player's game to take it", 5)
        except Failure:
            keeper.cmd({"cmd": "menu_close"})
            continue
        keeper.cmd({"cmd": "menu_close"})
        keeper.cmd({"cmd": "monsters", "hit": 0, "d": 1})
        until(lambda: monsters(keeper)[0]["ow"] == me[keeper] and not monsters(keeper)[0]["rest"], "it to come back", 5)
        caught += 1
        until(lambda: monsters(keeper)[0]["speed"] > 0, "it to move again", 3)
        if caught == 3:
            break
    expect(caught > 0, f"handed over in the middle of a teleport ({caught} times)")
