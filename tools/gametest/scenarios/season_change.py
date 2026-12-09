"""Two players sleep through the last day of spring: both wake on Summer 1
with the same world (crops that cannot grow in summer wither the same way)."""
import time

from gametest import expect, expect_equal, expect_same_world, settle, teleport
from gametest.scenarios._night import cal, finish_night, go_home

NAME = "season_change"
TAGS = ("night", "clock")
PLAYERS = 2
SETUP = "farm"


def run(session):
    session.connect()
    host, guest = session.host, session.guests[0]
    # Spring 28 on both (a calendar never jumps mid-day in play).
    for g in session.all:
        g.cmd({"cmd": "calendar", "day": 27})
    time.sleep(3)
    go_home(session.all)
    c0 = cal(host)
    for g in session.all:
        g.cmd({"cmd": "bed", "action": "sleep"})
    finish_night(session.all, c0)
    for g in session.all:
        settle(g)
    h, f = (g.cmd({"cmd": "calendar"}) for g in (host, guest))
    expect_equal(f["season"], h["season"], "the same season on both")
    expect(h["season"] == 1, f"the host is in summer ({h['season']})")
    teleport(session.all, "farm", 800, 800)
    expect_same_world(session.all, "near", timeout=20)
