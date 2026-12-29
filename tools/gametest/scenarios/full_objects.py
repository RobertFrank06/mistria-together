"""One player puts down every object the game knows; the other must have the same (see _full.py)."""
from gametest import expect, expect_same_world
from gametest.scenarios._full import TAGS, free  # noqa: F401

NAME = "full_objects"
PLAYERS = 2
SETUP = "farm"
BUILDING, STEP, ROW = 1, 8, 9


def run(session):
    session.connect()
    free(session.all)
    host = session.host
    s = host.state()
    x0, y0 = int(s["x"] // 8) // 2 * 2 - 40, int(s["y"] // 8) // 2 * 2 + 6
    x0 = max(8, x0)
    names = [n for n, c in host.cmd({"cmd": "names", "of": "object"})["names"]
             if c != BUILDING and not n.startswith("stairs")]     # stairs only stand in the house, in pairs
    refused = []
    size = ROW * 4
    for i in range(0, len(names), size):
        g = session.all[i // size % 2]
        g.cmd({"cmd": "clear_field", "x": x0, "y": y0, "x1": x0 + STEP * ROW + 8, "y1": y0 + STEP * 4 + 8}, timeout=40)
        batch = names[i:i + size]
        got = g.cmd({"cmd": "put_many", "list": [[n, x0 + STEP * (k % ROW), y0 + STEP * (k // ROW)] for k, n in enumerate(batch)]}, timeout=40)
        refused += got["refused"]
        expect_same_world(session.all, "grid", timeout=12)
    print(f"    {len(names) - len(refused)} of {len(names)} objects stood; refused: {refused[:20]}")
    expect(len(names) - len(refused) > 300, "most objects could be placed")
