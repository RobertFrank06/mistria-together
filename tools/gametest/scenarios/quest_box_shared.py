"""The box of a town-repair quest is everyone's, as the quest is: the farmhand can
open the box of a quest the host started, and once one player has handed in,
quest and box are done for both."""
from gametest import expect_equal, teleport, until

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
    until(lambda: guest.cmd({"cmd": "quest", "id": QUEST})["active"], "the farmhand to have the quest", 20)
    until(lambda: len(boxes(guest)) == 1 and len(boxes(host)) == 1, "one box in both games", 30)
    box = boxes(host)[0]
    teleport(session.all, box["room"], box["x"] * 8 + 12, box["y"] * 8 + 28)
    guest.cmd({"cmd": "quest_boxes", "open": True})
    until(lambda: items(guest)["menu"], "the farmhand can open the box", 15)
    until(lambda: guest.cmd({"cmd": "chest_close"}) is None or not items(guest)["menu"], "it closes", 15)
    until(lambda: items(host)["locks"] == [], "no lock left on the box", 15)
    host.cmd({"cmd": "quest_done", "id": QUEST})
    host.cmd({"cmd": "quest_boxes", "take": True})
    until(lambda: guest.cmd({"cmd": "quest", "id": QUEST})["done"], "the quest to be done for the farmhand", 20)
    until(lambda: len(boxes(guest)) == 0, "and the box gone", 20)
    expect_equal(len(boxes(host)), 0, "for both")
