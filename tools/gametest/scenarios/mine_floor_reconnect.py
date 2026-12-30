"""A farmhand loses the connection on a mine floor and comes back while still on it: what
the host broke, opened and beat there meanwhile is gone for it too."""
from gametest import expect, expect_same_world, settle, until
from gametest.scenarios._mines import enter
from gametest.scenarios.monsters_shared import count

NAME = "mine_floor_reconnect"
TAGS = ("mines",)
PLAYERS = 2
SETUP = "farm"
FPS = 60


def run(session):
    session.connect()
    host, guest = session.all
    for floor in (1, 2, 3, 4, 5, 6):
        enter(session, [floor, floor])
        if count(host) >= 2:
            break
    for g in session.all:
        settle(g, 30)
        g.cmd({"cmd": "arena", "heal": True})
    before = count(host)
    guest.stop_companion()
    guest.wait(lambda s: not s.get("online"), "the connection to be gone", 30)
    for _ in range(3):
        expect(host.cmd({"cmd": "mine_break"}) is not None, "the host breaks something")
    expect(host.cmd({"cmd": "monster_kill"})["killed"], "and kills a monster")
    guest.restart_companion()
    guest.wait(lambda s: s.get("online") and (s.get("sync") or {}).get("adopted"), "the farmhand to be back", 60)
    until(lambda: count(guest) == before - 1 == count(host), "the monster to be gone for the farmhand", 15)
    expect_same_world(session.all, "grid", timeout=15)
    expect(all(not g.state()["tick_errors"] for g in session.all), "no errors")
