"""The wedding of two players when one is much quicker through the morning, and when the
connection drops in the dressing room: the scene goes on for both."""
import time

from gametest import expect, settle, until
from gametest.scenarios._couple import C, sleep_all

NAME = "wedding_uneven"
TAGS = ("night", "progress", "scene")
PLAYERS = 2
SETUP = "farm"
FPS = 60


def press(g):
    s = g.cmd(C)["scene"]
    for c in ("summary_next", "outfit_ok", "textbox_next"):
        g.cmd({"cmd": c})
    return s


def run(session):
    session.connect()
    host, guest = session.all
    host.cmd({**C, "engaged": True})
    until(lambda: len(guest.cmd(C)["list"]) == 1, "the farmhand to know", 10)
    host.cmd({**C, "day": True})
    sleep_all(session)
    # The farmhand is dressed before the host has left the summary.
    until(lambda: press(guest) == "mt_wedding", "the farmhand's wedding to begin", 90)
    end = time.time() + 12
    while time.time() < end:
        press(guest)
        time.sleep(0.2)
    until(lambda: press(host) == "mt_wedding", "the host's wedding to begin", 40)
    until(lambda: press(host) and host.cmd(C)["partner"], "the host to see the other one: not after two minutes", 45)
    # The connection goes away in the middle and comes back.
    guest.stop_companion()
    time.sleep(3)
    guest.restart_companion()
    end = time.time() + 150
    while time.time() < end and any(g.cmd(C)["scene"] for g in session.all):
        for g in session.all:
            press(g)
        time.sleep(0.2)
    for g in session.all:
        expect(not g.cmd(C)["scene"], f"the wedding is over for {g.name}")
        expect(not g.state()["tick_errors"], f"no errors on {g.name}")
