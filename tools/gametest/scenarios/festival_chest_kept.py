"""The morning of the Spring Festival the game takes every Breath of Spring out
of the world and scores it. The ones in a shared chest count for each player,
and stay there for the others (review story S2)."""
import time

from gametest import expect_equal, until

NAME = "festival_chest_kept"
TAGS = ("progress", "items")
PLAYERS = 2
SETUP = "farm"
QUEST = "the_spring_festival"
FLOWER = "breath_of_spring"


def run(session):
    session.connect()
    host, guest = session.host, session.guests[0]
    at = host.cmd({"cmd": "twin_chest"})
    chest = {"x": at["x"], "y": at["y"], "item": FLOWER}

    def count(g):
        return g.cmd({"cmd": "ring_count", **chest})["count"]

    host.cmd({"cmd": "ring_in_chest", "count": 40, **chest})
    until(lambda: count(guest) == 40, "the flowers in the shared chest on both", 20)
    for g in session.all:
        g.cmd({"cmd": "quest_start", "id": QUEST})
    guest.cmd({"cmd": "give", "item": FLOWER, "count": 5})
    time.sleep(2)
    guest.cmd({"cmd": "quest_stage", "id": QUEST})
    time.sleep(5)
    expect_equal(guest.cmd({"cmd": "quest_score", "key": "spring_festival"})["score"], 45, "the farmhand is scored on its bag and the chest")
    expect_equal(guest.cmd({"cmd": "bag_count", "item": FLOWER})["n"], 0, "its own flowers are handed in")
    expect_equal(count(host), 40, "the chest keeps its flowers for the host")
    expect_equal(count(guest), 40, "and on the farmhand's side")
    host.cmd({"cmd": "quest_stage", "id": QUEST})
    time.sleep(2)
    expect_equal(host.cmd({"cmd": "quest_score", "key": "spring_festival"})["score"], 40, "the host's score has them too")
