"""Fire Breath: for a while the caster breathes fire in front of them, and the
fire breaks grid objects as a tool does (obj_fire_breath: a TarballBuilder
that picks, chops and destroys, as a bomb's does). On the shared farm the
farmhand breathes fire on rocks below them: the rocks it breaks must be gone
for the host too, and the ones it did not reach must stay on both
(docs/MECHANICS.md, "Fire breath spell")."""
import time

from gametest import FARM_X, FARM_Y, expect, expect_equal, until

NAME = "fire_breath_shared"
TAGS = ("sync",)
PLAYERS = 2
SETUP = "farm"
ROCK = "small_rock_stone_one"


def at(g, x, y):
    return g.cmd({"cmd": "object_at", "x": x, "y": y})["object"]


def run(session):
    session.connect()
    host, guest = session.host, session.guests[0]
    cx, cy = FARM_X // 8, FARM_Y // 8
    # Rocks below the farmhand (the spell turns the caster to face down), and
    # one far to the side that the fire cannot reach. Breakables are rooted on
    # even cells (Grid.gml write_node), so only even cells are used.
    spots = [(cx + dx, cy + dy) for dy in (2, 4, 6) for dx in (-2, 0, 2)]
    for x, y in spots:
        host.cmd({"cmd": "put", "x": x, "y": y, "object": ROCK})
    rocks = [(x, y) for x, y in spots if at(host, x, y) == ROCK]
    far = None
    for x, y in [(cx + dx, cy + dy) for dx in (30, -30, 40, -40) for dy in (0, -10, 10)]:
        host.cmd({"cmd": "put", "x": x, "y": y, "object": ROCK})
        if at(host, x, y) == ROCK:
            far = (x, y)
            break
    expect(len(rocks) >= 4 and far is not None, f"rocks on the host's farm ({rocks}, far {far})")
    rocks.append(far)
    until(lambda: all(at(guest, x, y) == ROCK for x, y in rocks), "the farmhand to have the rocks", 15)
    s = guest.cmd({"cmd": "spell", "name": "fire_breath"})
    expect(s["cast"] and not s["error"], f"the farmhand breathes fire ({s})")
    time.sleep(6)   # the breath lasts a few seconds
    g = [at(guest, x, y) for x, y in rocks]
    print(f"    after the breath, on the farmhand's farm: {g}")
    expect(any(o == "" for o in g), "the fire broke at least one rock for the farmhand")
    expect(g[-1] == ROCK, "the rock out of reach stays")
    until(lambda: [at(host, x, y) for x, y in rocks] == g, "the host to have the same rocks", 20)
    expect_equal([at(host, x, y) for x, y in rocks], g, "the same rocks on both farms")
