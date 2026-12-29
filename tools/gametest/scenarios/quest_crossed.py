"""A quest handed in at the moment the other player's word of an earlier stage arrives is
done for both all the same (found by full_story_1, 2026-12-29)."""
from gametest import expect, until
from gametest.scenarios._full import st

NAME = "quest_crossed"
TAGS = ("progress",)
PLAYERS = 2
SETUP = "farm"


def run(session):
    session.connect()
    host, guest = session.host, session.guests[0]
    for one, other, name in ((host, guest, "tea_with_hayden"), (guest, host, "stinky_stamina_potion")):
        one.cmd({"cmd": "quest_start", "id": name})
        until(lambda: st(other)["quests"].get(name) == 0, f"{name} to start for {other.name}", 10)
        one.cmd({"cmd": "quest_crossed", "id": name})
        until(lambda: st(other)["quests"].get(name) == -1, f"{name} to be done for {other.name}", 10)
    expect(True, "both quests are done for both")
