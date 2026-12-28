"""The monsters of a shared mine floor stand in the same place for everyone
(MtMonsters.gml): one player's game thinks for each, the others move it along.
A blow makes a monster the hitter's, and takes the same health in every game."""
import time

from gametest import expect, expect_equal, settle, until
from gametest.scenarios._mines import enter

NAME = "monsters_together"
TAGS = ("mines",)
PLAYERS = 2
SETUP = "farm"


def monsters(g, **kw):
    r = g.cmd({"cmd": "monsters", **kw})
    return r["me"], {m["i"]: m for m in r["l"] if m["share"]}


def run(session):
    session.connect()
    host, guest = session.host, session.guests[0]
    for floor in (2, 3, 4, 5, 6, 7):
        enter(session, [floor, floor])
        if monsters(host)[1]:
            break
    for g in session.all:
        settle(g, 30)
        g.cmd({"cmd": "arena", "heal": True})

    def owners():
        a, b = monsters(host)[1], monsters(guest)[1]
        return a and set(a) == set(b) and all(a[i]["ow"] == b[i]["ow"] >= 0 for i in a) and all(a[i]["rest"] != b[i]["rest"] for i in a)
    until(owners, "both games to agree who runs which monster", 20)
    i = sorted(monsters(host)[1])[0]

    def apart():
        a, b = monsters(host)[1], monsters(guest)[1]
        return max((abs(a[k]["x"] - b[k]["x"]) + abs(a[k]["y"] - b[k]["y"]) for k in a if k in b), default=0)
    host.cmd({"cmd": "monsters", "near": i})          # it wakes up and goes for the host
    worst = []
    for _ in range(12):
        time.sleep(0.4)
        worst.append(round(apart()))
    print(f"    floor {floor}, monster {i}: apart over 5 s {worst}")
    expect(sorted(worst)[len(worst) // 2] <= 24, "the monsters stand in the same place in both games")
    me = monsters(guest)[0]
    before = monsters(guest)[1][i]["hp"]
    guest.cmd({"cmd": "monsters", "hit": i, "d": 1})
    until(lambda: monsters(host)[1][i]["ow"] == me, "the monster to be the farmhand's after its blow", 5)
    until(lambda: monsters(host)[1][i]["hp"] <= before - 1, "the blow to count for the host", 5)
    guest.cmd({"cmd": "monsters", "hit": i, "d": 999})
    try:
        until(lambda: i not in monsters(guest)[1], "it to die in the farmhand's game", 15)
    finally:
        print("    after the last blow:", monsters(host)[1].get(i), monsters(guest)[1].get(i), guest.state()["paused"])
    until(lambda: i not in monsters(host)[1], "and in the host's", 5)
    expect_equal(host.cmd({"cmd": "mine_info"})["mk_recv"], 1, "told once")
