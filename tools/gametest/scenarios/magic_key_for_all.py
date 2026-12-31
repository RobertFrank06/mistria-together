"""The key to the priestess' door grows once. Each player gets one, so that nobody waits for
the one who has it, and the ones left over are gone when the door is open."""
from gametest import expect, until
from gametest.scenarios._full import st

NAME = "magic_key_for_all"
TAGS = ("progress", "items")
PLAYERS = 2
SETUP = "farm"
QUEST = "find_the_magic_key"


def keys(g):
    return g.cmd({"cmd": "bag_count", "item": "magic_key"})["n"]


def run(session):
    session.connect()
    host, guest = session.host, session.guests[0]
    guest.cmd({"cmd": "quest_start", "id": QUEST, "stage": 5})
    until(lambda: st(host)["quests"].get(QUEST) == 5, "the quest to be there for the host", 10)
    until(lambda: keys(host) == 1, "the host to have a key of its own", 10)
    guest.cmd({"cmd": "quest_done", "id": QUEST})
    until(lambda: st(host)["quests"].get(QUEST) == -1, "the quest done for both", 10)
    until(lambda: keys(host) == 0, "the key that is left over to be gone", 10)
    for g in session.all:
        expect(not g.state()["tick_errors"], f"no errors on {g.name}")
