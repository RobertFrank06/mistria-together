"""The box of a town-repair quest stands in the shared world, the quest is each
player's own. A player without the quest gets a notice instead of a broken menu, and
one who still needs the box has it again after another player handed in."""
import time

from gametest import expect, expect_equal, teleport, until

NAME = "quest_box_shared"
TAGS = ("progress", "items")
PLAYERS = 2
SETUP = "farm"
QUEST = "repair_the_bridge"


def boxes(g, **kw):
    return g.cmd({"cmd": "quest_boxes", **kw})["boxes"]


def items(g):
    return g.cmd({"cmd": "chest_state"})


def run(session):
    session.connect()
    host, guest = session.host, session.guests[0]
    host.cmd({"cmd": "quest_start", "id": QUEST, "stage": 1})
    box = boxes(host)[0]
    teleport(session.all, box["room"], box["x"] * 8 + 12, box["y"] * 8 + 28)
    guest.cmd({"cmd": "resync"})     # the box came to a room nobody was in: with the next world
    until(lambda: len(boxes(guest)) == 1, "the farmhand to see the host's box", 30)
    guest.cmd({"cmd": "quest_boxes", "open": True})
    time.sleep(3)
    state = items(guest)
    expect(not state["menu"], "no half-built menu for the farmhand")
    expect_equal(items(host)["locks"], [], "and no lock left on the box")
    # Now the farmhand has the quest too, and the host hands in.
    guest.cmd({"cmd": "quest_start", "id": QUEST, "stage": 1})
    time.sleep(1)
    host.cmd({"cmd": "quest_done", "id": QUEST})
    host.cmd({"cmd": "quest_boxes", "take": True})
    time.sleep(6)
    expect_equal(len(boxes(guest)), 1, "the farmhand still has a box for its quest")
    guest.cmd({"cmd": "quest_boxes", "open": True})
    until(lambda: items(guest)["menu"], "and can open it", 15)
    until(lambda: guest.cmd({"cmd": "chest_close"}) is None or not items(guest)["menu"], "it closes", 15)
    # The other way round: the farmhand hands in, the host still needs the box.
    host.cmd({"cmd": "quest_start", "id": QUEST, "stage": 1})
    time.sleep(1)
    guest.cmd({"cmd": "quest_done", "id": QUEST})
    guest.cmd({"cmd": "quest_boxes", "take": True})
    time.sleep(6)
    expect_equal(len(boxes(host)), 1, "the host still has a box for its quest")
