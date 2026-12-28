"""Animal Festival: the animals are the host's, so both players can enter the
same one. The entry is a personal quest artifact; the judging reads the
animal's hearts in each player's game: both must get the same score."""
import time

from gametest import expect, expect_equal, settle, until
from gametest.scenarios._night import cal, finish_night, go_home

NAME = "animal_festival_entry"
TAGS = ("animals", "progress")
PLAYERS = 2
SETUP = "farm"


def run(session):
    session.connect()
    host, guest = session.host, session.guests[0]
    host.cmd({"cmd": "animal_add"})
    # Weeks of care on the host's animal; the farmhand's game learns the
    # hearts from the morning snapshot (or from each pet, as a delta).
    host.cmd({"cmd": "animal_hearts", "points": 700})
    go_home(session.all)
    c0 = cal(host)
    for g in session.all:
        g.cmd({"cmd": "bed", "action": "sleep"})
    finish_night(session.all, c0)
    for g in session.all:
        settle(g, 60)
    until(lambda: not guest.state()["sync"]["want"], "the farmhand's copy of this morning's farm", 30)
    h = host.cmd({"cmd": "festival_enter"})
    f = guest.cmd({"cmd": "festival_enter"})
    print(f"    host {h}, farmhand {f}")
    expect_equal(f["idx"], h["idx"], "both entered the same animal")
    expect_equal(f["hearts"], h["hearts"], "the farmhand's game knows the animal's hearts")
    expect_equal(f["reward"], h["reward"], "both get the same prize tier")
