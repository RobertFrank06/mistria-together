"""Two players sleep through the last day of the year: both wake in year two, Spring 1,
with the same world (the yearly reset happens the same way)."""
import time

from gametest import expect, expect_equal, expect_same_world, settle, teleport
from gametest.scenarios._night import cal, finish_night, go_home

NAME = "new_year"
TAGS = ("night", "clock")
PLAYERS = 2
SETUP = "farm"


def run(session):
    session.connect()
    host, guest = session.host, session.guests[0]
    # Winter 28 on both (a calendar never jumps mid-day in play).
    for g in session.all:
        g.cmd({"cmd": "calendar", "day": 111})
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
    expect(h["season"] == 0 and h["year"] == f["year"] and h["year"] >= 1, f"both in spring of the next year ({h}, {f})")
    teleport(session.all, "farm", 800, 800)
    expect_same_world(session.all, "near", timeout=20)
