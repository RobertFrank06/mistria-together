"""The host saves during the day while an item lies on the farm and nobody is there:
it is in that save, once, and still there once for whoever goes on playing."""
import time

from gametest import FARM_ROOM, FARM_X, FARM_Y, expect_equal, settle, teleport, until
from gametest.scenarios._night import go_home
from gametest.scenarios.host_from_title import wait_page

NAME = "parked_items_saved"
TAGS = ("items",)
PLAYERS = 2
SETUP = "farm"


def lying(g):
    return sum(1 for i in g.cmd({"cmd": "items_near"})["items"] if i["item"] == "turnip")


def run(session):
    session.connect()
    host = session.host
    host.cmd({"cmd": "drop"})
    until(lambda: lying(host) == 1, "the drop to lie there", 10)
    time.sleep(2)
    go_home(session.all)
    time.sleep(3)       # the mod has it in its own list by now
    farm = host.cmd({"cmd": "save_info"})["name"] + " Farm"
    host.cmd({"cmd": "save"})
    time.sleep(2)
    teleport([host], FARM_ROOM, FARM_X, FARM_Y, 40)
    time.sleep(3)
    expect_equal(lying(host), 1, "after the save it lies there once")
    host.cmd({"cmd": "quit_to_title"})
    host.wait(lambda s: s.get("title"), "the host at the title", 60)
    time.sleep(2)
    host.cmd({"cmd": "ui_open", "page": "host"})
    wait_page(host, "mp_host")
    host.cmd({"cmd": "ui_tap", "label": farm})
    wait_page(host, "host_settings")
    host.cmd({"cmd": "ui_tap", "label": "Play"})
    host.wait(lambda s: s.get("in_world") and s.get("online"), "the saved farm", 90)
    settle(host, 40)
    teleport([host], FARM_ROOM, FARM_X, FARM_Y, 40)
    time.sleep(3)
    expect_equal(lying(host), 1, "and it is in the save, once")
