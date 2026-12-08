"""X56: an object the receiving game refuses to place (its own player stands on
the spot) is placed once the spot is free."""
import time

from gametest import FARM_X, FARM_Y, teleport, until

NAME = "live_place_refused"
TAGS = ("sync",)
PLAYERS = 2
SETUP = "farm"


def run(session):
    session.connect()
    host, guest = session.host, session.guests[0]
    time.sleep(3)
    cx, cy = FARM_X // 8, FARM_Y // 8
    teleport([guest], "farm", FARM_X + 40, FARM_Y)
    guest.cmd({"cmd": "put", "x": cx, "y": cy, "object": "basic_wood_chest_light"})
    time.sleep(3)
    teleport([host], "farm", FARM_X + 80, FARM_Y + 80)
    until(lambda: host.cmd({"cmd": "cell", "x": cx, "y": cy}).get("obj"),
          "the chest to appear on the host after it stepped away", 20)
