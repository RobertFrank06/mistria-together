"""Ripe crops of the old season are picked by the game on the night that ends it, and on
that Monday what lies about goes into the Lost and Found box. Once for the farm (the
host's box), not once more in the box of every farmhand."""
import time

from gametest import expect, expect_equal, settle, teleport
from gametest.scenarios._night import cal, finish_night, go_home

NAME = "season_crops_once"
TAGS = ("night", "items")
PLAYERS = 2
SETUP = "farm"


def run(session):
    session.connect()
    host, guest = session.host, session.guests[0]
    for g in session.all:
        g.cmd({"cmd": "scene_seen", "id": "lost_and_found", "set": True})
        g.cmd({"cmd": "calendar", "day": 27})
    spot = None
    at = host.cmd({"cmd": "place_free", "object": "water_sprite_statue_v1"})
    for dx, dy in ((4, 0), (-4, 0), (0, 4), (0, -4), (8, 0), (-8, 0)):
        c = {"x": at["x"] + dx, "y": at["y"] + dy}
        host.cmd({"cmd": "till", **c})
        if host.cmd({"cmd": "plant", **c})["planted"]:
            spot = c
            break
    expect(spot is not None, f"a turnip planted at {spot}")
    time.sleep(2)
    for g in session.all:
        r = g.cmd({"cmd": "ripen", **spot})
        expect(r["ripe"], f"ripe on {g.name}")
    item = {"cmd": "lost_count", "item": r["item"]}
    before = [g.cmd(item)["box"] for g in session.all]
    go_home(session.all)
    c0 = cal(host)
    for g in session.all:
        g.cmd({"cmd": "bed", "action": "sleep"})
    finish_night(session.all, c0)
    for g in session.all:
        settle(g, 60)
    time.sleep(1)
    h, f = (g.cmd(item) for g in session.all)
    print(f"    host {h}, farmhand {f}, a crop gives {r['count']}")
    expect_equal(h["box"] - before[0], r["count"], "the crop in the host's box")
    expect_equal(f["box"] - before[1], 0, "and not in the farmhand's too")
    expect_equal(f["ground"], h["ground"], "nor on the ground")
