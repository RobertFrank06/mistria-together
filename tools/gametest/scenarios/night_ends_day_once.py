"""The night starts while the host is neither in bed nor held (it got up just as
the night began): its day ends once. It used to end again at 2:00 on the clock,
which left the host in a second summary after the new day had begun."""
import time

from gametest import expect, expect_equal
from gametest.scenarios._night import cal, finish_night, go_home

NAME = "night_ends_day_once"
TAGS = ("night",)
PLAYERS = 2
SETUP = "farm"


def run(session):
    session.connect()
    host, guest = session.host, session.guests[0]
    go_home([guest])
    c0 = cal(host)
    guest.cmd({"cmd": "bed", "action": "sleep"})
    host.wait(lambda s: len((s.get("night") or {}).get("ready") or []) == 1, "the farmhand ready", 20)
    host.cmd({"cmd": "night_unready_run"})
    finish_night(session.all, c0)
    end = time.time() + 15
    while time.time() < end:
        host.cmd({"cmd": "textbox_next"})
        night = host.state().get("night") or {}
        if not night.get("eod"):
            break
        time.sleep(0.5)
    time.sleep(3)
    night = host.state().get("night") or {}
    expect(not night.get("eod") and not night.get("held"), f"no second summary for the host ({night})")
    expect_equal(cal(host), cal(guest), "both are in the same day")
