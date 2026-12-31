"""Waking up late (or a scene that skips time) moves nobody else's clock."""
import time

from gametest import expect
from gametest.scenarios._clock import clk, full, wait_close

NAME = "clock_no_skip"
TAGS = ("clock",)
PLAYERS = 2
FPS = 60
SETUP = "farm"


def run(session):
    session.connect()
    host, guest = session.host, session.guests[0]
    wait_close(host, guest, 150, "the clocks to settle after connecting")
    before = full(host)["st"]
    guest.cmd({"cmd": "clock", "jump": clk(guest) + 3600, "late": True})
    time.sleep(1.5)
    st_h, st_g = full(host)["st"], full(guest)["st"]
    expect(st_h - before < 400, f"host session time did not jump ({before} -> {st_h})")
    expect(abs(clk(guest) - clk(host)) <= 150, "guest clock did not skip ahead")
    expect(abs(st_g - st_h) <= 150, "guest session time follows the host")
