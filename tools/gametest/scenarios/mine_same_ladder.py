"""On a shared mine floor the ladder needs the same amount of breaking and
beating in every game, and hitting a rock without breaking it counts for nobody."""
import time

from gametest import expect, expect_equal
from gametest.scenarios._mines import enter

NAME = "mine_same_ladder"
TAGS = ("mines",)
PLAYERS = 2
SETUP = "farm"


def info(g):
    return g.cmd({"cmd": "mine_info"})


def run(session):
    session.connect()
    host, guest = session.host, session.guests[0]
    needs = []
    for floor in (2, 3, 4):
        enter(session, [floor, floor])
        a, b = info(host), info(guest)
        needs.append((a["need"], b["need"]))
    print(f"    needed for the ladder, host and farmhand: {needs}")
    expect(all(a == b and a > 0 for a, b in needs), f"the same on every floor ({needs})")
    score = info(guest)["score"]
    for x, y in host.cmd({"cmd": "roots_here"})["roots"]:
        try:
            host.cmd({"cmd": "hit", "x": x, "y": y})
        except Exception:
            continue    # nothing with hit points stands there
        break
    time.sleep(2)
    expect_equal(info(guest)["score"], score, "a hit is not a broken rock for the farmhand's ladder")
