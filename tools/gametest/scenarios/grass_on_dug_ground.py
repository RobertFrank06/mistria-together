"""The shovel leaves the grass on the cell it digs, and the game cannot load grass that
stands on dug ground: after a night the host still had it and the farmhand did not
(found by week_together). It is gone for both with the next world the host sends."""
from gametest import expect, expect_equal, expect_same_world, until
from gametest.scenarios.animal_products import night

NAME = "grass_on_dug_ground"
TAGS = ("sync", "night")
PLAYERS = 2
SETUP = "farm"


def run(session):
    session.connect()
    host, guest = session.all
    s = host.state()
    x, y = int(s["x"] // 8) // 2 * 2 + 4, int(s["y"] // 8) // 2 * 2

    def at(g, cy=y):
        return g.cmd({"cmd": "object_at", "x": x, "y": cy})["object"]

    for cy in (y, y + 4):
        cells = [(x + dx, cy + dy) for dx in (0, 1) for dy in (0, 1)]
        for cx, cz in cells:
            if host.cmd({"cmd": "root_here", "x": cx, "y": cz})["object"]:
                host.cmd({"cmd": "erase", "x": cx, "y": cz})
        until(lambda: not any(guest.cmd({"cmd": "root_here", "x": cx, "y": cz})["object"] for cx, cz in cells),
              "the cells to be empty for the farmhand too", 10)
        host.cmd({"cmd": "put", "x": x, "y": cy, "object": "grass_large"})
        until(lambda: at(guest, cy) == "grass_large", "the grass in both games", 10)
    host.cmd({"cmd": "shovel", "x": x, "y": y})
    expect_equal(at(host), "grass_large", "the game leaves the grass on the dug cell")
    expect_same_world(session.all, "near", timeout=10)
    night(session)
    for g in session.all:
        g.cmd({"cmd": "tp", "room": "farm", "x": s["x"], "y": s["y"]})
        g.wait(lambda t: t.get("room_name") == "farm", "on the farm", 40)
    expect_equal((at(host), at(guest)), ("", ""), "gone for both")
    expect("grass" in at(host, y + 4) and "grass" in at(guest, y + 4), "the grass beside it still stands")
    expect_same_world(session.all, "grid", timeout=10)
    ground = [g.cmd({"cmd": "ground"}) for g in session.all]
    expect(len(ground[0]) > 2, f"ground of several kinds and pictures ({len(ground[0])})")
    expect(ground[0] == ground[1], f"the whole farm's ground is the same, pictures too ({[(k, ground[0].get(k), ground[1].get(k)) for k in {*ground[0], *ground[1]} if ground[0].get(k) != ground[1].get(k)][:4]})")
