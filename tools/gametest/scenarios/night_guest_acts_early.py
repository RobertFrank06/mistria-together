"""V15: a guest that wakes before the host must not change the host's world,
which is still yesterday's until the host's own new day."""
import time

from gametest import FARM_ROOM, FARM_X, FARM_Y, expect, expect_equal, expect_same_world, teleport, until
from gametest.scenarios._night import cal, finish_night, go_home

NAME = "night_guest_acts_early"
TAGS = ("night", "sync")
PLAYERS = 2
CELL = {"x": 100, "y": 100}


def soil(game):
    return game.cmd(dict(CELL, cmd="farm_cell"))


def run(session):
    session.connect()
    host, guest = session.host, session.guests[0]
    go_home(session.all)
    before = soil(host)
    expect_equal(soil(guest), before, "both start with the same ground")
    day = cal(host)
    guest.cmd({"cmd": "bed", "action": "sleep"})
    host.cmd({"cmd": "bed", "action": "sleep"})
    for g in session.all:
        g.wait(lambda s: (s.get("night") or {}).get("eod_button"), "the summary button", 90)
    # Only the guest taps through: its morning comes first.
    finish_night([guest], day)
    host_day = cal(host)
    expect_equal(host_day, day, "the host is still on the old day")
    # Dismiss "Waiting for the host's morning" until it stops coming back.
    deadline = time.time() + 8
    while time.time() < deadline:
        guest.cmd({"cmd": "popup_close"})
        time.sleep(0.5)
    teleport([guest], FARM_ROOM, FARM_X, FARM_Y, 40)
    guest.cmd(dict(CELL, cmd="till"))
    guest.cmd(dict(CELL, cmd="water"))
    expect(soil(guest) != before, "the guest changed its ground")
    time.sleep(3)   # nothing may happen on the host
    expect_equal(soil(host), before, "the guest's early change does not reach the host")
    # Even a change that is sent anyway is not applied to yesterday.
    guest.cmd(dict(CELL, cmd="send_soil"))
    time.sleep(2)   # nothing may happen on the host
    expect_equal(soil(host), before, "the host takes no change between the night and its new day")
    finish_night([host], day)
    guest.wait(lambda s: (s.get("night") or {}).get("eod") is False, "the guest's summary gone", 30)
    until(lambda: soil(guest) == soil(host), "the guest takes the host's morning", 60)
    teleport([host], FARM_ROOM, FARM_X, FARM_Y, 40)
    expect_same_world(session.all, "near", timeout=20)
