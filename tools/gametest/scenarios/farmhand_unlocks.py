"""What a farmhand may do once the host's story opened it (MECHANICS.md,
Town and progress). The host has seen the scenes that open the Saturday
Market, essence, Caldarus' statue, the mines, the Deep Woods, the Summit and
the Lost and Found; the
farmhand joins and the night passes into a Saturday. Each game's own
requirement checks say what its player may use.

Those requirements are the player's own scene history; the host sends the
unlock-only scenes it has seen (`wu` field `sc`, DESIGN section 3)."""
import time

from gametest import expect, settle
from gametest.scenarios._night import cal, finish_night, go_home

NAME = "farmhand_unlocks"
TAGS = ("progress", "farmhand")
PLAYERS = 2
SETUP = "farm"

SCENES = ["repair_the_bridge_pt_2", "the_unusual_tree_pt_1", "the_unusual_tree_pt_2",
          "unlocking_the_mines_pt_2", "destroy_vines_eastern_road", "repair_the_summit_stairs",
          "lost_and_found", "translating_the_water_tablet", "translating_the_earth_tablet",
          "translating_the_fire_tablet"]
# Requirements read by name (`req`), beyond the `unlocks` summary.
REQS = ["use_water_tablet", "use_earth_tablet", "use_fire_tablet", "repaired_dragon_shrine", "use_dragon_shrine"]
CHECKS = ["market_req", "deep_woods", "summit", "essence", "statue", "mines", "lost_found"]


def run(session):
    session.connect()
    host, guest = session.host, session.guests[0]
    for s in SCENES:
        host.cmd({"cmd": "scene_mark", "id": s})
    # Friday, so the night brings a market day. Set on both: a calendar that
    # jumps in the middle of a day never happens in play.
    for g in session.all:
        g.cmd({"cmd": "calendar", "day": 4})
    time.sleep(3)
    go_home(session.all)
    c0 = cal(host)
    for g in session.all:
        g.cmd({"cmd": "bed", "action": "sleep"})
    finish_night(session.all, c0)
    for g in session.all:
        settle(g)
    h = host.cmd({"cmd": "unlocks"})
    f = guest.cmd({"cmd": "unlocks"})
    print(f"    host     {h}")
    print(f"    farmhand {f}")
    expect(h["day_type"] == 5 and f["day_type"] == 5, "both are on a Saturday")
    expect(h["market_active"] and h["market_stalls"] > 0, "the host has a market")
    failed = [k for k in CHECKS if h[k] and not f[k]]
    expect(f["market_active"] and f["market_stalls"] == h["market_stalls"],
           f"the farmhand has the same market ({f['market_stalls']} stalls, host {h['market_stalls']})")
    expect(not failed, f"the farmhand may do what the host opened (missing: {failed})")
    rf = [r for r in REQS if host.cmd({"cmd": "req", "id": r})["pass"] and not guest.cmd({"cmd": "req", "id": r})["pass"]]
    expect(not rf, f"the farmhand has the tablets and the shrine (missing: {rf})")
