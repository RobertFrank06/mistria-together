"""Monsters on a shared mine floor: a kill counts for everyone (MECHANICS.md,
Mines; decision 5). Both games build the floor from the host's seed, so they
hold the same monsters in the same order; when one player kills one, the
other game removes that monster (`mk`) without dropping things of its own: what
it leaves is announced by the killer's game (monster_drops)."""
import time

from gametest import Failure, expect, expect_equal, settle, until
from gametest.scenarios._mines import enter

NAME = "monsters_shared"
TAGS = ("mines",)
PLAYERS = 2
SETUP = "farm"
C = {"cmd": "pet_monsters"}


def count(g):
    return g.cmd(C)["monsters"]


def run(session):
    session.connect()
    host, guest = session.host, session.guests[0]
    # A floor with at least two monsters (floor 1 has one on some days).
    for floor in (1, 2, 3, 4, 5, 6):
        enter(session, [floor, floor])
        if count(host) >= 2:
            break
    # A first visit opens the "Tutorial: The Mines" popup, which pauses that
    # game: a paused game does not take the other's kill. Close it as a player would.
    for g in session.all:
        settle(g, 30)
    # The floor's monsters attack players standing still: a beaten player's game
    # runs the dying scene and the clinic (found in mine_enemy_floor). Make them
    # invulnerable, as that scenario does.
    for g in session.all:
        g.cmd({"cmd": "arena", "heal": True})
    h0, f0 = count(host), count(guest)
    print(f"    monsters on floor {floor}: host {h0}, farmhand {f0}")
    expect(h0 >= 2, "the floor has two monsters, one for each player to kill (retry if the day's floor 1 has fewer)")
    expect_equal(f0, h0, "both games built the same monsters")
    # A kill is sent as a number, so the number must mean the same monster in
    # both games (they were once numbered by instance id, which can differ).
    mh, mg = host.cmd({"cmd": "mine_info"})["mids"], guest.cmd({"cmd": "mine_info"})["mids"]
    expect_equal(mh, mg, "both games numbered the monsters in the same order")
    k = host.cmd({"cmd": "monster_kill"})
    expect(k["killed"], "the host killed a monster")
    print(f"    the host's kill: {k}")
    try:
        until(lambda: count(guest) == f0 - 1, "the farmhand's copy of that monster to go", 10)
    except Failure:
        for g in session.all:
            mi = g.cmd({"cmd": "mine_info"})
            print(f"    {g.name}: monsters {count(g)}, kills sent {mi['mk_sent']}, received {mi['mk_recv']}, paused {g.state().get('paused')}, tracked floor {mi['mons_floor']} in room {mi['room']}, mids {mi['mids']}, alive {mi['alive']}, gone {mi['gone']}, kills [id, counted, seen] {mi['kills']}")
        print(f"    the host's kill: {k}")
        raise
    expect_equal(count(host), h0 - 1, "the host's own count dropped by one")
    # And the other way round.
    kg = guest.cmd({"cmd": "monster_kill"})
    print(f"    the farmhand's kill: {kg}")
    try:
        until(lambda: count(host) == h0 - 2, "the host's copy of the farmhand's kill to go", 10)
    except Failure:
        for g in session.all:
            mi = g.cmd({"cmd": "mine_info"})
            print(f"    {g.name}: monsters {count(g)}, kills sent {mi['mk_sent']}, received {mi['mk_recv']}, tracked floor {mi['mons_floor']} in room {mi['room']}, mids {mi['mids']}, alive {mi['alive']}, gone {mi['gone']}, kills [id, counted, seen] {mi['kills']}")
        print(f"    the farmhand's kill: {kg}")
        raise
    time.sleep(2)
    expect_equal(count(guest), f0 - 2, "no kill came back to the farmhand twice")
