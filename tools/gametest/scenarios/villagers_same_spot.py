"""Villagers do the same thing in every game: which shelf they look at, where they sit
and in what pose. The game picks it at random; the host's pick counts (MtStory.gml)."""
import time

from gametest import expect, settle

NAME = "villagers_same_spot"
TAGS = ("progress",)
PLAYERS = 2
SETUP = "farm"


def run(session):
    session.connect()
    host, guest = session.host, session.guests[0]
    for g in session.all:
        g.cmd({"cmd": "tp", "room": "general_store_store", "x": 200, "y": 300})
        settle(g)
    # The clock runs on to where the shops are busy, both games together.
    host.cmd({"cmd": "clock", "set": 10 * 3600})
    guest.cmd({"cmd": "clock", "set": 10 * 3600})
    time.sleep(10)
    same = other = 0
    here = 0
    odd = []
    for _ in range(45):
        time.sleep(1)
        a, b = host.cmd({"cmd": "villagers"}), guest.cmd({"cmd": "villagers"})
        for n in set(a["busy"]) & set(b["busy"]):
            x, y = a["busy"][n], b["busy"][n]
            if x[4] or y[4] or a["at"][n] != b["at"][n]:
                continue    # one of them is still on its way
            here += a["at"][n] == "general_store_store"
            if x[:4] == y[:4]:
                same += 1
            else:
                other += 1
                odd.append((n, a["at"][n], x, y))
    print(f"    the same {same}, not the same {other}, {here} of them in the players' room; {odd[:6]}", flush=True)
    expect(same >= 100 and here >= 20, "villagers were busy")
    # For a moment, when the host's has just picked the next thing.
    expect(other <= same * 0.05, "they do the same in both games")
    for g in session.all:
        expect(not g.state()["tick_errors"], f"no errors on {g.name}")
