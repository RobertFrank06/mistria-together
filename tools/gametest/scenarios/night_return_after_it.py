"""A farmhand sits at its summary when its connection drops. The host ends the
night and is in the new day when the farmhand comes back: it is let go, not
held until the next night."""
import time

from gametest import expect_equal
from gametest.scenarios._night import cal, go_home

NAME = "night_return_after_it"
TAGS = ("night", "farmhand")
PLAYERS = 2
SETUP = "farm"


def run(session):
    session.connect()
    host, guest = session.host, session.guests[0]
    go_home(session.all)
    c0 = cal(host)
    for g in session.all:
        g.cmd({"cmd": "bed", "action": "sleep"})
    guest.wait(lambda s: (s.get("night") or {}).get("eod_button"), "the farmhand's summary", 60)
    guest.cmd({"cmd": "session_off"})
    end = time.time() + 60
    while cal(host) == c0 and time.time() < end:
        host.cmd({"cmd": "summary_next"})
        time.sleep(0.5)
    time.sleep(3)
    guest.cmd({"cmd": "session_join", "addr": "127.0.0.1"})
    guest.wait(lambda s: s.get("online"), "the farmhand is back", 40)
    time.sleep(3)
    end = time.time() + 40
    while cal(guest) == c0 and time.time() < end:
        guest.cmd({"cmd": "summary_next"})
        time.sleep(0.5)
    expect_equal(cal(guest), cal(host), "the farmhand is in the host's day")
