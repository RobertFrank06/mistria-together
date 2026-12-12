"""Items the game parks in an empty room (eggs in the coop) and nobody takes
stay there overnight, as in a solo game, and are not doubled: after two
nights with nobody in the coop both players see the same eggs, and one taken
by the farmhand is gone for the host (TODO 1b: the host tracks them by day
and parks them again at day end)."""
import time

from gametest import expect, expect_equal, settle
from gametest.scenarios.animal_products import bag, eggs, night

NAME = "parked_items_overnight"
TAGS = ("animals", "items")
PLAYERS = 2
SETUP = "farm"


def dbg(g):
    d = g.cmd({"cmd": "items_dbg"})
    return {k: d.get(k) for k in ("adopted", "meta", "tracked")}


def enter(g, dyn):
    g.cmd({"cmd": "goto_dyn", "dyn": dyn})
    deadline = time.time() + 15
    while time.time() < deadline:
        g.cmd({"cmd": "popup_close"})
        if g.state().get("room_name", "").endswith("coop") and not g.state().get("paused"):
            break
        time.sleep(0.5)
    time.sleep(1)
    g.cmd({"cmd": "popup_close"})


def steady(g, quiet=3, timeout=20):
    """The eggs on the floor and in the bag once no pickup is under way (an
    egg flying to the player still counts as on the floor)."""
    last, since, end = None, time.time(), time.time() + timeout
    while time.time() < end:
        now = (len(eggs(g)), bag(g))
        if now != last:
            last, since = now, time.time()
        elif time.time() - since >= quiet:
            break
        time.sleep(0.5)
    return last


def run(session):
    session.connect()
    host, guest = session.host, session.guests[0]
    host.cmd({"cmd": "animal_add"})
    night(session)
    for g in session.all:
        g.cmd({"cmd": "animal_ready"})
    night(session)
    for g in session.all:
        g.cmd({"cmd": "animal_ready"})
    print(f"    host items after night 1: {dbg(host)}")
    night(session)
    print(f"    host items after night 2: {dbg(host)}")
    dyn = host.cmd({"cmd": "coops"})["dyns"][0]
    enter(guest, dyn)
    settle(guest, 30)
    g_floor, g_bag = steady(guest)
    print(f"    the farmhand, after two nights, finds {g_floor} on the floor and picked up {g_bag}")
    expect(g_floor + g_bag >= 2, "yesterday's egg was kept overnight")
    enter(host, dyn)
    settle(host, 30)
    h = len(eggs(host)) + bag(host)
    print(f"    the host then finds {h}")
    expect_equal(h, g_floor, "the host finds only the eggs the farmhand left, none doubled")
