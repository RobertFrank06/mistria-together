"""A host and two farmhands over a poor internet connection (about 250 ms ping,
uneven, 5% loss): what one farmhand does reaches the others, a contested item
has one taker, nobody drops out, the night passes and the worlds are the same."""
import time

from gametest import RIG_PORT, FARM_ROOM, FARM_X, FARM_Y, expect, expect_equal, expect_same_world, settle, teleport, until
from gametest.lagproxy import LagProxy
from gametest.scenarios._night import cal, finish_night, go_home

NAME = "lag_play_together"
TAGS = ("sync", "items", "night")
PLAYERS = 3
SETUP = "farm"


def near(g):
    return len(g.cmd({"cmd": "items_near"})["items"])


def turnips(g):
    return g.cmd({"cmd": "inv_count", "item": "turnip"})["count"]


def run(session):
    host, one, two = session.host, *session.guests
    host.cmd({"cmd": "animal_add"})
    with LagProxy(int(RIG_PORT), delay=0.08, jitter=0.08, loss=0.05) as net:
        session.connect(addr=f"127.0.0.1:{net.port}")
        for g in session.all:
            settle(g, 30)
        time.sleep(3)

        # Things the first farmhand does, seen by the host and the second.
        one.cmd({"cmd": "animals", "pet": True})
        one.cmd({"cmd": "bin_put", "count": 3})
        want = one.cmd({"cmd": "bin_value"})["value"]
        for g in (host, two):
            until(lambda g=g: g.cmd({"cmd": "animals"})["animals"][0]["pat"], f"{g.name} to see the pet", 15)
            until(lambda g=g: g.cmd({"cmd": "bin_value"})["value"] == want, f"{g.name} to see the bin", 15)
        expect_equal(len({g.cmd({"cmd": "animals"})["animals"][0]["hp"] for g in session.all}), 1, "the same heart points")

        # Everyone grabs the host's item at once.
        had = sum(turnips(g) for g in session.all)
        host.cmd({"cmd": "drop"})
        until(lambda: all(near(g) == 1 for g in session.all), "the item to lie there for all", 15)
        time.sleep(1.5)
        for g in session.all:
            g.cmd({"cmd": "pickup_nearest"})
        time.sleep(5)
        expect_equal(sum(turnips(g) for g in session.all) - had, 1, "one of them has it")
        expect_equal([near(g) for g in session.all], [0, 0, 0], "and it lies nowhere")

        go_home(session.all)
        c0 = cal(host)
        for g in session.all:
            g.cmd({"cmd": "bed", "action": "sleep"})
        finish_night(session.all, c0)
        expect_equal(len({cal(g) for g in session.all}), 1, "the same new day for all")
        for g in session.all:
            settle(g, 30)
        teleport(session.all, FARM_ROOM, FARM_X, FARM_Y)
        expect_same_world(session.all, "grid", timeout=20)
        expect(all(g.state().get("online") for g in session.all), "nobody dropped out")
        print(f"    packets passed {net.passed}, lost {net.lost}")
