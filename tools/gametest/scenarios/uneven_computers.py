"""One player's computer manages 60 frames a second and the other's 40, or one goes
up and down: the other player's walk is still drawn evenly, on both."""
import time

from gametest import expect
from gametest.scenarios.spike_lag import walk

NAME = "uneven_computers"
TAGS = ("sync",)
PLAYERS = 2
FPS = 60
SETUP = "farm"
CASES = [("both quick", 0, 0, 0), ("the farmhand's slow", 0, 25, 0), ("the host's slow", 25, 0, 0), ("the farmhand's up and down", 0, 22, 12),
         ("both very slow", 40, 40, 0)]


def judge(steps):
    """Steps that stood still or jumped, against the usual one."""
    usual = sorted(steps)[len(steps) // 2]
    return {"frames": len(steps), "usual": round(usual, 2), "still": sum(1 for s in steps if s < 0.3 * usual),
            "jumps": sum(1 for s in steps if s > 2 * usual), "largest": round(max(steps) / usual, 1)}


def run(session):
    session.connect()
    host, guest = session.all
    time.sleep(3)
    bad = []
    for name, slow_host, slow_guest, swing in CASES:
        host.cmd({"cmd": "slow", "ms": slow_host})
        guest.cmd({"cmd": "slow", "ms": slow_guest, "swing": swing})
        time.sleep(6)
        for turn in (1.0, -1.0):
            j = judge(walk(host, guest, turn, 200))
            print(f"    {name}: {j}, fps {[round(g.cmd({'cmd': 'slow'})['fps']) for g in session.all]}", flush=True)
            # Another program on this computer may cost a frame or two.
            if j["still"] + j["jumps"] > max(3, j["frames"] * 0.04):
                bad.append((name, j))
    for g in session.all:
        g.cmd({"cmd": "slow", "ms": 0})
    expect(not bad, f"walks drawn evenly ({bad})")
