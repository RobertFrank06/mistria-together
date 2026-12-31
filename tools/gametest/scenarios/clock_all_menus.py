"""Time stands still while every player has a menu open, and goes on when the first one
closes theirs."""
import time

from gametest import expect
from gametest.scenarios._clock import full, wait_close

NAME = "clock_all_menus"
TAGS = ("clock",)
PLAYERS = 2
FPS = 60
SETUP = "farm"


def st(session):
    return [full(g)["st"] for g in session.all]


def run(session):
    session.connect()
    host, guest = session.host, session.guests[0]
    wait_close(host, guest, 150, "the clocks to settle after connecting")
    for first in (host, guest):
        for g in session.all:
            g.cmd({"cmd": "menu_open"})
        time.sleep(1)
        a = st(session)
        time.sleep(4)
        b = st(session)
        expect(all(y - x <= 60 for x, y in zip(a, b)), f"time stands still ({a} -> {b})")
        first.cmd({"cmd": "menu_close"})
        time.sleep(4)
        c = st(session)
        expect(all(z - y > 120 for y, z in zip(b, c)), f"and goes on ({b} -> {c})")
        for g in session.all:
            g.cmd({"cmd": "menu_close"})
        wait_close(host, guest, 150, "both clocks")
