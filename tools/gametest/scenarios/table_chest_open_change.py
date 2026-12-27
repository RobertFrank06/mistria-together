"""One player has the chest on a table open while another changes what is in it: the
open menu goes on with the chest that is there, and nothing is lost."""
import time

from gametest import expect, expect_equal, until
from gametest.scenarios._night import go_home

NAME = "table_chest_open_change"
TAGS = ("items",)
PLAYERS = 2
SETUP = "farm"


def run(session):
    session.connect()
    host, guest = session.host, session.guests[0]
    go_home(session.all)
    for x, y in [(x, y) for y in range(0, 50, 2) for x in range(0, 46, 3)]:
        if any(host.cmd({"cmd": "cell", "x": x + i, "y": y + j})["obj"] for i in (0, 3, 5) for j in (0, 3, 5)):
            continue
        host.cmd({"cmd": "put", "x": x, "y": y, "object": "basic_table_oak"})
        if host.cmd({"cmd": "cell", "x": x + 1, "y": y + 1})["obj"] == "basic_table_oak":
            break
    host.cmd({"cmd": "put", "x": x + 1, "y": y + 1, "object": "basic_wood_chest_light"})
    until(lambda: guest.cmd({"cmd": "cell", "x": x + 1, "y": y + 1})["obj"] == "basic_table_oak", "the table for the farmhand", 10)
    time.sleep(1.5)
    chest = {"cmd": "table_chest", "x": x, "y": y}
    for g in session.all:
        g.cmd({"cmd": "pos", "x": x * 8 + 24, "y": y * 8 + 60})
    guest.cmd({"cmd": "chest_open", "x": x, "y": y, "on_table": True})
    until(lambda: guest.cmd({"cmd": "chest_state"})["menu"], "the farmhand's chest menu to open", 10)
    host.cmd({**chest, "put": 3})
    until(lambda: guest.cmd(chest)["turnips"] == 3, "the host's three to reach the farmhand", 15)
    now = guest.cmd({"cmd": "chest_in_room"})
    expect(now["held"] and now["live"], f"the open chest is still the one in the room ({now})")
    guest.cmd({"cmd": "chest_close"})
    until(lambda: not guest.cmd({"cmd": "chest_state"})["menu"], "the menu to close", 10)
    time.sleep(2)
    expect_equal([g.cmd(chest)["turnips"] for g in session.all], [3, 3], "three in the chest for both")
