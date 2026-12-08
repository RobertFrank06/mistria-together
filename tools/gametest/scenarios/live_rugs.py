"""X61: a rug or path placed by either player reaches the other and stays after a night."""
import time

from gametest import FARM_X, FARM_Y, expect_same_world, teleport
from gametest.scenarios._night import cal, finish_night, go_home

NAME = "live_rugs"
TAGS = ("sync",)
PLAYERS = 2
SETUP = "farm"


def run(session):
    session.connect()
    host, guest = session.host, session.guests[0]
    time.sleep(3)
    teleport([guest], "farm", FARM_X + 60, FARM_Y)
    guest.cmd({"cmd": "put", "x": 108, "y": 106, "object": "color_paving_stone_v01"})
    teleport([host], "farm", FARM_X - 40, FARM_Y)
    host.cmd({"cmd": "put", "x": 96, "y": 106, "object": "color_paving_stone_v01"})
    expect_same_world(session.all, "grid", timeout=20)
    go_home(session.all)
    c0 = cal(host)
    host.cmd({"cmd": "bed", "action": "sleep"})
    guest.cmd({"cmd": "bed", "action": "sleep"})
    finish_night(session.all, c0)
    time.sleep(5)
    teleport(session.all, "farm", FARM_X, FARM_Y)
    expect_same_world(session.all, "grid", timeout=20)
