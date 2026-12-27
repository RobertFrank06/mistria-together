"""A farmhand's internet dies without a word and comes back after the session was
given up. Until anybody notices, it spends gold and walks over an item of the
host's: the gold stays spent, the item exists once, and after a few seconds the
farm is out of reach."""
import time

from gametest import RIG_PORT, expect, expect_equal, until
from gametest.lagproxy import LagProxy
from gametest.scenarios._wallet import expect_ledger_matches, gold, setup_golds, wait_gold

NAME = "lag_silent_outage"
TAGS = ("wallet", "items", "farmhand", "sync")
PLAYERS = 2
HOSTING = {"wallet": "separate"}
SETUP = "farm"


def near(g):
    return len(g.cmd({"cmd": "items_near"})["items"])


def carried(g):
    return sum(g.cmd({"cmd": "inv_count", "item": i})["count"] for i in ("turnip", "potato"))


def outage(net, host, guest, spend, held=None):
    """The line dies, the farmhand spends, and it is back a while later."""
    net.silent = True
    time.sleep(1)
    guest.cmd({"cmd": "spend", "amount": spend})
    if held:
        held()
    guest.wait(lambda s: not s.get("online"), "the farmhand's game gives up", 60)
    host.wait(lambda s: len(s.get("peers", [])) == 0, "the host's game too", 60)
    net.silent = False
    guest.wait(lambda s: (s.get("sync") or {}).get("adopted"), "back on the farm", 90)
    time.sleep(3)


def run(session):
    with LagProxy(int(RIG_PORT), delay=0.03, jitter=0.01, loss=0) as net:
        session.connect(addr=f"127.0.0.1:{net.port}")
        host, guest = session.host, session.guests[0]
        setup_golds(session)
        time.sleep(2)
        info = host.cmd({"cmd": "bin_info"})
        bin_at = {"x": info["x"], "y": info["y"]}
        host.cmd({"cmd": "drop"})
        until(lambda: near(host) == 1 and near(guest) == 1, "the item to lie there for both", 15)
        time.sleep(1.5)
        # A short stall: what the farmhand drops meanwhile is there for the host after it.
        net.silent = True
        time.sleep(7)
        guest.cmd({"cmd": "drop", "item": "potato", "dx": -120})
        time.sleep(2)
        net.silent = False
        until(lambda: near(host) == 2, "the potato to reach the host", 40)
        expect_equal([near(g) for g in session.all], [2, 2], "both see both items after a short stall")
        had = carried(host) + carried(guest)

        def held():
            guest.cmd({"cmd": "pickup_nearest"})
            time.sleep(7)
            expect(guest.state()["online"], "nobody has given up yet")
            expect_equal(guest.cmd({"cmd": "tool_targets", **bin_at})["count"], 0, "a tool hits nothing on a dead line")

        outage(net, host, guest, 50, held)
        lying = near(host)
        have = carried(host) + carried(guest) - had
        expect_equal(have + lying, 2, f"each item exists once (in bags {have}, on the ground {lying})")
        expect(wait_gold(guest, 450, "farmhand"), f"the gold stays spent ({gold(guest)})")
        expect_ledger_matches(session)
        expect_equal(guest.cmd({"cmd": "tool_targets", **bin_at})["count"], 1, "tools work again")

        # Dropped on a dead line and taken back once the game has given up: still the farmhand's.
        potatoes = lambda g: g.cmd({"cmd": "inv_count", "item": "potato"})["count"]
        bag = potatoes(guest)
        net.silent = True
        time.sleep(7)
        guest.cmd({"cmd": "drop", "item": "potato", "dx": 40})
        guest.wait(lambda s: not s.get("online"), "the farmhand's game gives up", 60)
        time.sleep(2)
        until(lambda: guest.cmd({"cmd": "pickup_nearest"}) and potatoes(guest) == bag + 1, "its own potato in the bag", 15, step=1)
        host.wait(lambda s: len(s.get("peers", [])) == 0, "the host's game too", 60)
        net.silent = False
        guest.wait(lambda s: (s.get("sync") or {}).get("adopted"), "back on the farm", 90)
        time.sleep(2)

        host.cmd({"cmd": "wallet", "mode": "shared", "now": True})
        time.sleep(3)
        pool = gold(host)
        outage(net, host, guest, 70)
        expect(wait_gold(host, pool - 70, "the pool"), f"the shared gold is spent too ({pool} -> {gold(host)})")
        expect(wait_gold(guest, pool - 70, "the pool"), f"the farmhand sees the same ({gold(guest)})")
