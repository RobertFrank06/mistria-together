"""A chest with items stands on a table. The farmhand puts more in while the
host stands in the same room: nothing falls to the host's floor, and both
chests hold the same."""
import time

from gametest import expect_equal, until
from gametest.scenarios._night import go_home

NAME = "table_chest_watched"
TAGS = ("items",)
PLAYERS = 2
SETUP = "farm"


def run(session):
    session.connect()
    host, guest = session.host, session.guests[0]
    # Tables stand indoors: the first spot in the house that takes one (6x6 cells).
    go_home(session.all)
    spots = [(x, y) for y in range(0, 50, 2) for x in range(0, 46, 3)]
    for x, y in spots:
        if any(host.cmd({"cmd": "cell", "x": x + i, "y": y + j})["obj"] for i in (0, 3, 5) for j in (0, 3, 5)):
            continue
        host.cmd({"cmd": "put", "x": x, "y": y, "object": "basic_table_oak"})
        if host.cmd({"cmd": "cell", "x": x + 1, "y": y + 1})["obj"] == "basic_table_oak":
            break
    at = {"cmd": "cell", "x": x + 1, "y": y + 1}
    host.cmd({"cmd": "put", "x": x + 1, "y": y + 1, "object": "basic_wood_chest_light"})
    expect_equal(host.cmd(at)["obj"], "basic_table_oak", "the table stands in the house")
    until(lambda: guest.cmd(at)["obj"] == "basic_table_oak", "the table to reach the guest", 10)
    time.sleep(1.5)     # the chest on it, if it came as a second change
    chest = {"cmd": "table_chest", "x": x, "y": y}
    host.cmd({"cmd": "pos", "x": x * 8 + 24, "y": y * 8 + 60})
    guest.cmd({"cmd": "pos", "x": x * 8 + 24, "y": y * 8 + 60})
    host.cmd({**chest, "put": 5})
    until(lambda: guest.cmd(chest)["turnips"] == 5, "the first five to reach the farmhand", 15)
    guest.cmd({**chest, "put": 2})
    until(lambda: host.cmd(chest)["turnips"] == 7, "the farmhand's two to reach the host", 15)
    time.sleep(2)
    lying = [g.cmd({"cmd": "items_near"})["items"] for g in session.all]
    expect_equal([len(i) for i in lying], [0, 0], "nothing lies on either floor")
    expect_equal([g.cmd(chest)["turnips"] for g in session.all], [7, 7], "seven in the chest for both")
