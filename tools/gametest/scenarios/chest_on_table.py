"""A chest that stands on a table (in the table's own small grid) opens for a
farmhand too, once the host has answered. It has to be drawn there as well: it was
invisible until the room was entered again (2026-12-29)."""
import time

from gametest import expect, expect_equal, until
from gametest.scenarios._night import go_home

NAME = "chest_on_table"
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
    guest.cmd({"cmd": "chest_open", "x": x, "y": y, "on_table": True})
    until(lambda: guest.cmd({"cmd": "chest_state"})["menu"], "the guest's chest menu to open", 10)
    expect(guest.cmd({"cmd": "chest_state"})["menu"], "the guest can open the chest on the table")
