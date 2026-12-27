"""How long single frames get on a developed farm (hundreds of objects, sixty full
chests): the scan, walking onto the farm, building and loading a world."""
import time

from gametest import FARM_X, FARM_Y, expect, until
from gametest.scenarios._night import go_home

NAME = "spike_big_farm"
TAGS = ("spike",)
PLAYERS = 2
SETUP = "farm"
OBJECTS, CHEST_EVERY = 3000, 22


def times(g, **kw):
    return {k: round(v / 1000, 1) for k, v in g.cmd({"cmd": "sync_times", **kw}).items() if isinstance(v, (int, float))}


def run(session):
    host, guest = session.host, session.guests[0]
    made = host.cmd({"cmd": "farm_fill", "n": OBJECTS, "chests": CHEST_EVERY, "object": "apiary",
                     "chest": "basic_wood_chest_light"}, timeout=60)
    print(f"    {made}")
    expect(made["objects"] >= 1000, "a big farm")
    session.connect(timeout=120)
    time.sleep(8)
    for g in session.all:
        g.cmd({"cmd": "sync_times", "clear": True})
    time.sleep(10)
    for g in session.all:
        print(f"    {g.name}, ms, standing on the farm: {times(g)}")
    for _ in range(2):
        go_home(session.all)
        time.sleep(3)
        for g in session.all:
            g.cmd({"cmd": "tp", "room": "farm", "x": FARM_X, "y": FARM_Y})
        until(lambda: all(abs((g.state().get("x") or 0) - FARM_X) < 4 for g in session.all), "back on the farm", 30)
        time.sleep(3)
        for g in session.all:
            print(f"    {g.name}, ms, walked onto the farm: {times(g)}")
    for g in session.all:
        print(f"    {g.name}: {g.state()['fps']:.0f} fps")
