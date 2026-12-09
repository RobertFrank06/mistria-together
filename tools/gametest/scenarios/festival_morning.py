"""Two players sleep into a festival day (Spring 17, the Spring Festival):
both wake free to play on the same day, and both can walk into town."""
import time

from gametest import expect, expect_equal, settle, teleport
from gametest.scenarios._night import cal, finish_night, go_home

NAME = "festival_morning"
TAGS = ("night", "progress")
PLAYERS = 2
SETUP = "farm"
DAY = 15   # Spring 16; the night brings Spring 17


def run(session):
    session.connect()
    host, guest = session.host, session.guests[0]
    for g in session.all:
        g.cmd({"cmd": "calendar", "day": DAY})
    time.sleep(3)
    go_home(session.all)
    c0 = cal(host)
    for g in session.all:
        g.cmd({"cmd": "bed", "action": "sleep"})
    finish_night(session.all, c0)
    for g in session.all:
        settle(g, 60)
    expect_equal(cal(guest), cal(host), "the same day on both")
    expect(cal(host) == (DAY + 1) * 86400, f"festival day ({cal(host)})")
    teleport(session.all, "town", 800, 600, timeout=60)
    for g in session.all:
        settle(g, 60)
    print(f"    host {host.state().get('loc')}, farmhand {guest.state().get('loc')}")
