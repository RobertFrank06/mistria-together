"""The host, shared mines on, is already on floor 3 when the farmhand joins: it
broke objects, killed a monster and opened a chest there while alone. The
farmhand comes to the same floor with all of that done, and no ladder opens for
it alone."""
import time

from gametest import expect, expect_equal, expect_same_world, join_farmhand, settle, until

NAME = "mine_host_alone_first"
TAGS = ("mines",)
PLAYERS = 2
SETUP = "farm"
FLOOR = 3


def info(g):
    return g.cmd({"cmd": "mine_info"})


def run(session):
    host, guest = session.host, session.guests[0]
    host.cmd({"cmd": "session_host"})
    host.wait(lambda s: s.get("online"), "host online", 40)
    host.cmd({"cmd": "mines", "on": True})
    host.cmd({"cmd": "mine", "floor": FLOOR})
    host.wait(lambda s: s.get("loc") == f"dng:{FLOOR}", "host on the floor", 90)
    settle(host, 30)
    host.cmd({"cmd": "arena", "heal": True})
    time.sleep(1)
    for _ in range(2):
        host.cmd({"cmd": "mine_break"})
        time.sleep(0.8)
    s = host.state()
    put = host.cmd({"cmd": "mine_chest", "x": int(s["x"]) // 8 + 6, "y": int(s["y"]) // 8, "put": True})
    x, y = put["x"], put["y"]
    time.sleep(1)
    host.cmd({"cmd": "mine_chest", "x": x, "y": y, "open": True})
    until(lambda: host.cmd({"cmd": "mine_chest", "x": x, "y": y})["open"], "the chest to open", 10)
    monsters = host.cmd({"cmd": "pet_monsters"})["monsters"]
    if monsters:
        host.cmd({"cmd": "monster_kill"})
        time.sleep(1)
    expect(host.cmd({"cmd": "mine_chest", "x": x, "y": y})["open"], "the host's chest is open")
    left = host.cmd({"cmd": "pet_monsters"})["monsters"]
    join_farmhand(session, guest, "Mia")
    guest.wait(lambda s: (s.get("progress") or {}).get("mines"), "the guest knows the mines are shared", 20)
    time.sleep(1)
    guest.cmd({"cmd": "mine", "floor": FLOOR})
    guest.wait(lambda s: s.get("loc") == f"dng:{FLOOR}", "guest on the floor", 90)
    settle(guest, 30)
    guest.cmd({"cmd": "arena", "heal": True})
    time.sleep(2)
    a, b = info(host), info(guest)
    print(f"    ladder: host {a['score']}/{a['need']}, farmhand {b['score']}/{b['need']}; monsters {monsters} -> {left}")
    expect_same_world(session.all, "grid", timeout=10)
    expect(guest.cmd({"cmd": "mine_chest", "x": x, "y": y})["open"], "the opened chest is open for the farmhand")
    expect(guest.cmd({"cmd": "mine_chest", "x": x, "y": y})["drawn_open"], "and drawn open")
    expect_equal(guest.cmd({"cmd": "pet_monsters"})["monsters"], left, "the dead monster is dead for the farmhand")
    expect_equal(b["ladders"], a["ladders"], "no ladder of its own for the farmhand")
