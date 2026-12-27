"""The farmhand's day ends on the farm, where it still stands while the summary shows.
The host is through first: its morning must not come in under the farmhand's summary
(its button locked for good). The next night works for both."""
import time

from gametest import FARM_ROOM, FARM_X, FARM_Y, expect, expect_equal, teleport, until
from gametest.scenarios._night import cal, finish_night, go_home

NAME = "night_faint_on_farm"
TAGS = ("night",)
PLAYERS = 2
SETUP = "farm"


def night(g):
    return g.state().get("night") or {}


def run(session):
    session.connect()
    host, guest = session.host, session.guests[0]
    go_home([host])
    teleport([guest], FARM_ROOM, FARM_X, FARM_Y, 40)
    c0 = cal(host)
    guest.cmd({"cmd": "faint"})
    host.cmd({"cmd": "bed", "action": "sleep"})
    for g in session.all:
        g.wait(lambda s: (s.get("night") or {}).get("eod_button") and not s["night"].get("eod_locked"), "the summary button", 90)
    finish_night([host], c0)
    time.sleep(8)       # the host's morning has long arrived
    n = night(guest)
    print(f"    farmhand: {({k: n.get(k) for k in ('eod', 'eod_button', 'eod_locked', 'held')})}, day {cal(guest)} (was {c0})")
    expect(n.get("eod") and not n.get("eod_locked"), "the farmhand can still press its button")
    expect_equal(cal(guest), c0, "and is still on the day it is looking at")
    finish_night([guest], c0)
    until(lambda: cal(guest) == cal(host), "both on the same day", 40)
    time.sleep(3)
    go_home(session.all)
    c1 = cal(host)
    for g in session.all:
        g.cmd({"cmd": "bed", "action": "sleep"})
    finish_night(session.all, c1)
    expect_equal(cal(guest), cal(host), "the next night runs too")
