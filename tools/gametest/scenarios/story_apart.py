"""A story scene plays only for the players in the same place. The other one goes on
playing and gets what comes of it: the scene counts as seen, its quest goes on, a tool or
the sealing scroll is given to it too, but no reward of a quest it was not there for."""
from gametest import expect, expect_equal, settle, teleport, until
from gametest.scenarios._full import st

NAME = "story_apart"
TAGS = ("progress", "scene")
PLAYERS = 2
SETUP = "farm"
SCENE = "delivering_the_sealing_scroll"


def count(g, item):
    return g.cmd({"cmd": "bag_count", "item": item})["n"]


def play_alone(one, other, scene):
    one.cmd({"cmd": "scene_play", "id": scene})
    until(lambda: st(one)["running"] == scene, f"{scene} to start", 20)
    seen = []

    def over():
        seen.append(st(other)["running"])
        one.cmd({"cmd": "opening_skip"})
        return not st(one)["running"] and scene in st(one)["seen"]
    until(over, "the scene to end", 40)
    until(lambda: scene in st(other)["seen"], f"{other.name} to hear of it", 20)
    expect(scene not in seen, f"{other.name}, elsewhere, plays on")
    settle(one, 30)


def run(session):
    session.connect()
    host, guest = session.host, session.guests[0]
    teleport([host], "farm", 800, 800)
    teleport([guest], "town", 1000, 1300)
    until(lambda: count(host, "sealing_scroll") == 0 and count(guest, "sealing_scroll") == 0, "empty hands", 10)
    play_alone(host, guest, SCENE)
    until(lambda: count(host, "sealing_scroll") == 1, "the host's scroll", 20)
    until(lambda: count(guest, "sealing_scroll") == 1, "the farmhand's scroll", 20)
    # A reward for those who were there only; a tool for everyone.
    juice = "mixed_fruit_juice"
    for one, other in ((host, guest), (guest, host)):
        quest, item = ("friday_at_the_sleeping_dragon_inn", juice) if one is host else ("do_a_bro_a_favor", "pick_axe_worn")
        one.cmd({"cmd": "quest_start", "id": quest})
        until(lambda: st(other)["quests"].get(quest) == 0, f"{quest} for both", 10)
        had = count(other, item)
        one.cmd({"cmd": "quest_done", "id": quest})
        until(lambda: st(other)["quests"].get(quest) == -1, f"{quest} done for {other.name}", 10)
        expect_equal(count(other, item) - had, 1 if item != juice else 0, f"{item} for {other.name}, who was elsewhere")
    # Beside each other both get it.
    teleport(session.all, "farm", 800, 800)
    host.cmd({"cmd": "quest_start", "id": "tea_with_hayden"})
    until(lambda: st(guest)["quests"].get("tea_with_hayden") == 0, "the quest for both", 10)
    had = count(guest, "cup_of_tea")
    host.cmd({"cmd": "quest_done", "id": "tea_with_hayden"})
    until(lambda: count(guest, "cup_of_tea") == had + 1, "the farmhand beside the host to get the tea", 10)
    for g in session.all:
        expect(not g.state()["tick_errors"], f"no errors on {g.name}")
