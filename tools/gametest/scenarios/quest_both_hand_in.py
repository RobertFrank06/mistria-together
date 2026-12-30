"""A quest that the other player moved on meanwhile: a letter read late does not start it
again, a hand-in window that was open does not hand it in twice, what happened while the
farm was loading counts, and both get the recipes of the last tablet."""
from gametest import expect, expect_equal, until
from gametest.scenarios._full import st

NAME = "quest_both_hand_in"
TAGS = ("progress",)
PLAYERS = 2
SETUP = "farm"
FORGED = ["dragon_forged_fang", "dragon_forged_horn", "dragon_forged_core", "dragon_forged_powder"]


def at(g, q):
    return st(g)["quests"].get(q)


def run(session):
    session.connect()
    host, guest = session.host, session.guests[0]
    for one, other, q in ((host, guest, "tea_with_hayden"), (guest, host, "stinky_stamina_potion")):
        one.cmd({"cmd": "quest_start", "id": q})
        until(lambda: at(other, q) == 0, f"{q} for both", 10)
        other.cmd({"cmd": "quest_hand_in", "open": True, "id": q})
        one.cmd({"cmd": "quest_done", "id": q})
        until(lambda: at(other, q) == -1, f"{q} done for {other.name}", 10)
        r = other.cmd({"cmd": "quest_hand_in"})
        expect_equal(r["failed"], "", f"{other.name} presses the button of a window that is out of date")
        other.cmd({"cmd": "quest_letter", "id": q})
        expect_equal(at(other, q), -1, f"{other.name} reads the letter late: still done")

    guest.cmd({"cmd": "story_late", "hold": True})
    host.cmd({"cmd": "quest_start", "id": "the_dragonsworn_tablet", "stage": 2})
    host.cmd({"cmd": "quest_done", "id": "the_dragonsworn_tablet"})
    until(lambda: at(host, "the_dragonsworn_tablet") == -1, "the host to be done with the tablet", 5)
    guest.cmd({"cmd": "story_late", "hold": False})
    until(lambda: at(guest, "the_dragonsworn_tablet") == -1, "the farmhand to hear of it after loading", 10)
    expect(all(guest.cmd({"cmd": "recipes", "items": FORGED}).values()), "the farmhand has the four recipes too")
    for g in session.all:
        expect(not g.state()["tick_errors"], f"no errors on {g.name}")
