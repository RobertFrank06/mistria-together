"""What a player does to an object next to them (a hit on a tree or a rock)
shows on the other screen at once, not up to two thirds of a second later."""
import time

from gametest import expect
from gametest.scenarios.live_conflict import at, sturdy_objects

NAME = "hit_seen_fast"
TAGS = ("sync",)
PLAYERS = 2
SETUP = "farm"
CELL = 8


def run(session):
    session.connect()
    host, guest = session.host, session.guests[0]
    took = []
    for x, y in sturdy_objects(host)[:4]:
        host.cmd({"cmd": "tp", "room": "farm", "x": x * CELL, "y": (y + 2) * CELL})
        time.sleep(1.3)     # the object is known on both sides, its report limit is over
        for gap in (0.63, 0.81):    # not in step with any scan
            before = at(guest, x, y)
            host.cmd({"cmd": "hit", "x": x, "y": y})
            start = time.time()
            while at(guest, x, y) == before and time.time() - start < 3:
                pass
            took.append(time.time() - start)
            time.sleep(gap)
    took.sort()
    print("hit to seen, ms: " + " ".join(f"{t * 1000:.0f}" for t in took))
    expect(len(took) >= 4, f"enough hits measured ({len(took)})")
    expect(took[len(took) // 2] < 0.25, f"seen within a quarter second ({took[len(took) // 2] * 1000:.0f} ms)")
