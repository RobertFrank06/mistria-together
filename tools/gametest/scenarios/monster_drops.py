"""What a monster leaves lies there for both players, whoever killed it: the other one
can pick it up, and each coin pays once."""
import time

from gametest import expect, expect_equal, settle, until
from gametest.scenarios._mines import enter
from gametest.scenarios._wallet import gold
from gametest.scenarios.monsters_special import monsters, only, play_on

NAME = "monster_drops"
TAGS = ("mines", "items", "wallet")
PLAYERS = 2
SETUP = "farm"


def lying(g):
    return sorted(i["item"] for i in g.cmd({"cmd": "items_near"})["items"])


def run(session):
    session.connect()
    host, guest = session.all
    enter(session, [2, 2])
    for g in session.all:
        settle(g, 30)
        play_on(g)
        g.cmd({"cmd": "items_clear"})
    for killer, other in ((host, guest), (guest, host)):
        left = []
        for _ in range(15):     # many leave nothing
            only(session, "sapling", dx=70)
            until(lambda: len(monsters(host)) == 1 and len(monsters(guest)) == 1, "one monster in both games", 10)
            spot = monsters(killer)[0]
            killer.cmd({"cmd": "monsters", "hit": 0, "d": 9999})
            until(lambda: not monsters(host) and not monsters(guest), "it to be dead in both games", 15)
            time.sleep(1.5)
            left = lying(killer)
            if left:
                break
        print(f"    {killer.name}'s kill left {left}")
        expect(left, "a monster left something")
        until(lambda: lying(other) == lying(killer), f"{other.name} to see the same ({lying(other)})", 5)
        coins = left.count("mob_coin")
        before = gold(host)
        expect_equal(gold(guest), before, "one purse")
        other.cmd({"cmd": "pos", "x": spot["x"], "y": spot["y"]})
        until(lambda: play_on(other) and not lying(other) and not lying(killer), "the other to pick it all up", 15)
        time.sleep(1.5)
        expect_equal((gold(host), gold(guest)), (before + coins,) * 2, f"{coins} coins paid once")
        for g in session.all:
            play_on(g)
            expect(not g.state()["tick_errors"], f"no errors on {g.name}")
        other.cmd({"cmd": "pos", "x": killer.state()["x"], "y": killer.state()["y"]})
