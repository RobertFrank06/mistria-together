"""Every request of the townsfolk and every rank and crown quest, taken by one player and
handed in by the other (see _full.py)."""
from gametest import expect, until
from gametest.scenarios._full import TAGS, free, same, st  # noqa: F401

NAME = "full_quests"
PLAYERS = 2
SETUP = "farm"


def run(session):
    session.connect()
    free(session.all)
    names = session.host.cmd({"cmd": "quest_names"})["names"]
    expect(len(names) > 200, f"{len(names)} quests")
    left = []
    for i in range(0, len(names), 10):
        one, two = session.all if i // 10 % 2 else session.all[::-1]
        batch = [n for n in names[i:i + 10] if n not in st(one)["quests"]]
        for n in batch:
            one.cmd({"cmd": "quest_start", "id": n})
        until(lambda: all(n in st(two)["quests"] for n in batch), f"{batch} to be taken for {two.name}", 20)
        for n in batch:
            two.cmd({"cmd": "quest_done", "id": n})
        until(lambda: all(st(one)["quests"].get(n) == -1 for n in batch), f"{batch} to be done for {one.name}", 20)
        free(session.all)
        left += [n for n in batch if st(two)["quests"].get(n) != -1]
    expect(not left, f"every quest is done ({left})")
    same(session.all, "all quests")
