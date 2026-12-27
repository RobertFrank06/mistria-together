"""The host's day ends on the farm, where it still stands while its summary shows. The
farmhand is through first and must wait for the morning, not be sent yesterday's world."""
import time

from gametest import FARM_ROOM, FARM_X, FARM_Y, expect, expect_equal, teleport, until
from gametest.scenarios._night import cal, finish_night, go_home

NAME = "night_guest_first_host_on_farm"
TAGS = ("night",)
PLAYERS = 2
SETUP = "farm"


def run(session):
    session.connect()
    host, guest = session.host, session.guests[0]
    go_home([guest])
    teleport([host], FARM_ROOM, FARM_X, FARM_Y, 40)
    c0 = cal(host)
    host.cmd({"cmd": "faint"})
    guest.cmd({"cmd": "bed", "action": "sleep"})
    for g in session.all:
        g.wait(lambda s: (s.get("night") or {}).get("eod_button") and not s["night"].get("eod_locked"), "the summary button", 90)
    finish_night([guest], c0)
    new = cal(guest)
    expect(new > c0, "the farmhand's own new day has begun")
    for _ in range(16):
        guest.cmd({"cmd": "popup_close"})
        time.sleep(0.5)
        if cal(guest) != new:
            break
    expect_equal(cal(guest), new, "it is not put back to yesterday")
    finish_night([host], c0)
    until(lambda: cal(host) == cal(guest), "the same day for both", 40)
