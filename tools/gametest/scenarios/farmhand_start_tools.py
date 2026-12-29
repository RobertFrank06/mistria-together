"""A farmhand that comes when the story's first scenes are over gets the tools they
hand out, once: not again when it joins again, and not what the farm has not reached."""
import time

from gametest import expect_equal, join_farmhand, until

NAME = "farmhand_start_tools"
TAGS = ("farmhand", "progress", "items")
PLAYERS = 2
MODES = ["new", "title"]

START = {"hoe_worn": 1, "watering_can_worn": 1, "seed_turnip": 3, "seed_tulip": 3}


def bag(g, items):
    return {i: g.cmd({"cmd": "bag_count", "item": i})["n"] for i in items}


def run(session):
    host, guest = session.host, session.guests[0]
    host.cmd({"cmd": "scene_mark", "id": "farm_introduction"})
    host.cmd({"cmd": "session_host"})
    host.wait(lambda s: s.get("online"), "host online", 40)
    join_farmhand(session, guest, "Mia")
    until(lambda: bag(guest, START) == START, "the tools and seeds of the first day", 10)
    later = {"axe_worn": 0, "pick_axe_worn": 0}
    expect_equal(bag(guest, later), later, "nothing the farm has not reached")

    # Away while the story goes on: the axe is there on coming back, the rest not twice.
    guest.cmd({"cmd": "quit_to_title"})
    guest.wait(lambda s: s.get("title"), "back at the title", 60)
    host.cmd({"cmd": "scene_mark", "id": "the_unusual_tree_pt_1"})
    join_farmhand(session, guest, "")
    until(lambda: bag(guest, later)["axe_worn"] == 1, "the axe of the scene it missed", 10)
    time.sleep(1)
    expect_equal(bag(guest, START), START, "nothing twice")
    expect_equal(guest.state()["tick_errors"], {}, "no errors")
