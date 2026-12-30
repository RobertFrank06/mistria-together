"""The connection drops while a player chooses clothes for the wedding: the dressing room
ends all the same."""
import time

from gametest import expect, until
from gametest.scenarios._couple import C, sleep_all
from gametest.scenarios.wedding_uneven import press

NAME = "wedding_connection_lost"
TAGS = ("night", "progress", "scene")
PLAYERS = 2
SETUP = "farm"
FPS = 60


def run(session):
    session.connect()
    host, guest = session.all
    host.cmd({**C, "engaged": True})
    until(lambda: len(guest.cmd(C)["list"]) == 1, "the farmhand to know", 10)
    host.cmd({**C, "day": True})
    sleep_all(session)
    for g in session.all:
        until(lambda: press(g) == "mt_wedding", f"{g.name}'s wedding to begin", 90)
    until(lambda: guest.cmd({"cmd": "ui_page"}) is not None and guest.cmd({"cmd": "wedding_info"}) is not None, "the farmhand to answer", 10)
    guest.stop_companion()
    guest.wait(lambda s: not s.get("online"), "the connection to be gone", 30)
    end = time.time() + 60
    while time.time() < end and not guest.cmd(C)["partner"]:
        press(guest)
        time.sleep(0.2)
    expect(guest.cmd(C)["partner"], "the farmhand's wedding goes on")
    expect(not guest.state()["tick_errors"], "no errors")
