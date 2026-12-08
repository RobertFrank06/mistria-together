"""X41: a player who reaches a floor after the host broke things on it sees them gone."""
import time

from gametest import expect, expect_same_world

NAME = "mine_floor_late_arrival"
TAGS = ("mines",)
PLAYERS = 2
SETUP = "farm"


def run(session):
    session.connect()
    host, guest = session.host, session.guests[0]
    host.cmd({"cmd": "mines", "on": True})
    for g in session.all:
        g.wait(lambda s: (s.get("progress") or {}).get("mines"), "mines setting known", 20)
    time.sleep(1)
    host.cmd({"cmd": "mine", "floor": 1})
    host.wait(lambda s: s.get("loc") == "dng:1", "host on floor 1", 90)
    time.sleep(3)
    for _ in range(3):
        r = host.cmd({"cmd": "mine_break"})
        expect(r is not None, f"the host broke an object ({r})")
        time.sleep(1)
    guest.cmd({"cmd": "mine", "floor": 1})
    guest.wait(lambda s: s.get("loc") == "dng:1", "guest on floor 1", 90)
    time.sleep(3)
    expect_same_world(session.all, "grid", timeout=15)
