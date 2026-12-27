"""A chest on a table, three players. What one farmhand puts in reaches the others; and
loading the host's world again leaves no second chest in the game's list, which
crafting would pay from."""
import time

from gametest import expect_equal, until
from gametest.scenarios._night import go_home

NAME = "table_chest_snapshot"
TAGS = ("items", "sync")
PLAYERS = 3
SETUP = "farm"


def run(session):
    session.connect()
    host, one, two = session.host, *session.guests
    go_home(session.all)
    for x, y in [(x, y) for y in range(0, 50, 2) for x in range(0, 46, 3)]:
        if any(host.cmd({"cmd": "cell", "x": x + i, "y": y + j})["obj"] for i in (0, 3, 5) for j in (0, 3, 5)):
            continue
        host.cmd({"cmd": "put", "x": x, "y": y, "object": "basic_table_oak"})
        if host.cmd({"cmd": "cell", "x": x + 1, "y": y + 1})["obj"] == "basic_table_oak":
            break
    at = {"cmd": "cell", "x": x + 1, "y": y + 1}
    host.cmd({"cmd": "put", "x": x + 1, "y": y + 1, "object": "basic_wood_chest_light"})
    for g in session.guests:
        until(lambda g=g: g.cmd(at)["obj"] == "basic_table_oak", f"the table to reach {g.name}", 10)
    time.sleep(1.5)
    chest = {"cmd": "table_chest", "x": x, "y": y}
    for g in session.all:
        g.cmd({"cmd": "pos", "x": x * 8 + 24, "y": y * 8 + 60})
    one.cmd({**chest, "put": 5})
    for g in (host, two):
        until(lambda g=g: g.cmd(chest)["turnips"] == 5, f"the five to reach {g.name}", 15)
    time.sleep(2)
    expect_equal([g.cmd(chest)["turnips"] for g in session.all], [5, 5, 5], "five for everybody, and they stay")
    def listed(g):
        s = g.cmd({"cmd": "storage_stale"})
        return s["live"] + s["stale"]

    before = listed(two)
    for _ in range(2):
        n = (two.state().get("sync") or {}).get("applied")
        two.cmd({"cmd": "resync"})
        until(lambda: (two.state().get("sync") or {}).get("applied") != n, "the world loaded again", 40)
        time.sleep(1)
    expect_equal(two.cmd({"cmd": "storage_stale"})["stale"], 0, "no chest in the list that stands nowhere")
    expect_equal(listed(two), before, "as many chests in the list as before")
    expect_equal(two.cmd(chest)["turnips"], 5, "and five in the one on the table")
