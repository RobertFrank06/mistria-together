"""The auto feeder (built into large coops and barns) fills the troughs from
its own stock every morning (`Stable.gml`, the same day-end code as the
Animal Sprite Statue). The farmhand fills one in the host's large coop: the
host sees the stock, the host's night fills the trough once, and both players
wake to the same trough and the same stock left."""
import time

from gametest import Failure, expect, expect_equal, settle, until
from gametest.scenarios.animal_products import night
from gametest.scenarios.parked_items_overnight import enter

NAME = "auto_feeder_shared"
TAGS = ("animals", "sync")
PLAYERS = 2
SETUP = "farm"
STOCK = 20


def feeder(g, dyn):
    return g.cmd({"cmd": "feeder_get", "dyn": dyn})


def has_feeder(g, dyn):
    try:
        return feeder(g, dyn) is not None
    except Failure:
        return False


def run(session):
    session.connect()
    host, guest = session.host, session.guests[0]
    dyn = host.cmd({"cmd": "animal_add", "building": "large_coop"})["dyn"]
    night(session)
    # Under load the farmhand is up before the host's morning, with the coop, is there.
    until(lambda: has_feeder(guest, dyn), "the coop on the farmhand's farm", 30)
    enter(guest, dyn)
    settle(guest, 30)
    # Walk up to it first, as a player does, then fill it.
    guest.cmd({"cmd": "feeder_place", "walk_only": True})
    time.sleep(3)
    got = guest.cmd({"cmd": "feeder_place", "count": STOCK})
    expect_equal(got["stock"], STOCK, f"the farmhand's feeder holds {STOCK} grass seed")
    deadline = time.time() + 20
    while time.time() < deadline and feeder(host, dyn)["stock"] != STOCK:
        time.sleep(0.5)
    expect_equal(feeder(host, dyn)["stock"], STOCK, "the host sees the feeder's stock")
    t0 = feeder(host, dyn)["trough"]
    guest.cmd({"cmd": "tp", "room": "farm", "x": 800, "y": 800})
    time.sleep(2)
    night(session)
    h, g = feeder(host, dyn), feeder(guest, dyn)
    print(f"    trough before {t0}; after the night: host {h}, farmhand {g}")
    expect(h["trough"] > 0, "the host's trough was filled")
    expect(0 < STOCK - h["stock"] <= h["trough"] + 1, "the stock went down by what was put in the trough")
    expect_equal((g["stock"], g["trough"]), (h["stock"], h["trough"]), "the farmhand has the same stock and trough")
