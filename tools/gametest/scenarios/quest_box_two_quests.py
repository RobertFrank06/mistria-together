"""Two town quests hand in at the same cell (the inn, and the second round of
food reserves). Alone they never overlap; two players can be at different ones.
Each finds the box under its own quest (review story S1)."""
import time

from gametest import expect, expect_equal, teleport, until

NAME = "quest_box_two_quests"
TAGS = ("progress", "items")
PLAYERS = 2
SETUP = "farm"
INN = "repair_the_inn"
FOOD = "replenishing_mistrias_food_reserves_2"


def boxes(g, **kw):
    return g.cmd({"cmd": "quest_boxes", **kw})["boxes"]


def menu(g):
    return g.cmd({"cmd": "chest_state"})["menu"]


def opens(g):
    g.cmd({"cmd": "quest_boxes", "open": True})
    until(lambda: menu(g), f"{g.name}'s box menu", 15)
    until(lambda: g.cmd({"cmd": "chest_close"}) is None or not menu(g), "it closes", 15)


def run(session):
    session.connect()
    host, guest = session.host, session.guests[0]
    host.cmd({"cmd": "quest_start", "id": INN, "stage": 1})
    box = boxes(host)[0]
    teleport(session.all, box["room"], box["x"] * 8 + 12, box["y"] * 8 + 28)
    guest.cmd({"cmd": "resync"})
    until(lambda: len(boxes(guest)) == 1, "the farmhand to see the host's box", 30)

    # The farmhand gets to its own quest with the box standing there.
    guest.cmd({"cmd": "quest_start", "id": FOOD, "stage": 0})
    time.sleep(2)
    guest.cmd({"cmd": "quest_stage", "id": FOOD})
    until(lambda: boxes(guest)[0]["quest"] == FOOD, "the box under the farmhand's quest", 10)
    time.sleep(4)
    expect_equal(boxes(host)[0]["quest"], INN, "still the inn's box for the host")
    expect_equal(boxes(guest)[0]["quest"], FOOD, "and the food box for the farmhand")
    opens(guest)
    until(lambda: not host.cmd({"cmd": "chest_state"})["locks"], "the farmhand to free the box", 10)
    opens(host)
    for g in session.all:
        expect_equal(g.state()["tick_errors"], {}, f"no errors on {g.name}")
    # The farmhand is gone: the host can still hand in.
    guest.cmd({"cmd": "session_off"})
    time.sleep(3)
    opens(host)
    expect(True, "the host's box works after the farmhand left")
