"""Water sprite statues (the game's sprinklers) water the soil around them at
day end while they hold essence. The statue is a farm object: an essence
stone the farmhand puts in reaches the host, the host's day end waters the
soil and uses one charge, and both players wake to the same charge left (not
one used in each game). Soil dries every morning, so the watering shows as
growth: a turnip inside its reach grows a day, one
outside it does not, the same in both games."""
import time

from gametest import expect, expect_equal
from gametest.scenarios.animal_products import night

NAME = "sprinkler_shared"
TAGS = ("sync", "night")
PLAYERS = 2
SETUP = "farm"


def supply(g, x, y, want=None, timeout=15):
    deadline = time.time() + timeout
    n = None
    while time.time() < deadline:
        n = g.cmd({"cmd": "essence_get", "x": x, "y": y})["supply"]
        if want is None or n == want:
            return n
        time.sleep(0.5)
    return n


def run(session):
    session.connect()
    host, guest = session.host, session.guests[0]
    at = host.cmd({"cmd": "place_free", "object": "water_sprite_statue_v1"})
    x, y = at["x"], at["y"]
    expect_equal(supply(guest, x, y, 0), 0, "the farmhand has the empty statue")
    # A turnip inside its reach (2 * sprinkler = 4 cells) and one outside.
    def plant(spots):
        for cx, cy in spots:
            host.cmd({"cmd": "till", "x": cx, "y": cy})
            if host.cmd({"cmd": "plant", "x": cx, "y": cy})["planted"]:
                return (cx, cy)
        return None
    near = plant([(x + 4, y), (x - 4, y), (x, y + 4), (x, y - 4)])
    far = plant([(x + dx, y + dy) for dx in (-16, 16, 0) for dy in (-16, 0, 16) if (dx, dy) != (0, 0)])
    expect(near is not None and far is not None, f"turnips planted near {near} and out of reach {far}")
    time.sleep(2)
    crop = lambda g, c: g.cmd({"cmd": "crop_get", "x": c[0], "y": c[1]})["days"]
    expect_equal(crop(guest, near), 0, "the farmhand has the new turnip")
    # Today's weather decides it: rain skips sprinklers outdoors.
    host.cmd({"cmd": "weather", "w": 0})
    guest.cmd({"cmd": "essence_put", "x": x, "y": y, "item": "essence_stone_tiny"})
    # The tiny stone holds 1: a charge is visible on the host.
    expect_equal(supply(host, x, y, 1), 1, "the farmhand's essence stone reaches the host")
    night(session)
    h, g = supply(host, x, y), supply(guest, x, y)
    print(f"    after the night: host charge {h}, farmhand charge {g}")
    expect_equal(h, 0, "the host's day end used the charge")
    expect_equal(g, h, "the farmhand has the same charge left")
    hn, hf, gn, gf = crop(host, near), crop(host, far), crop(guest, near), crop(guest, far)
    print(f"    turnip days: host near {hn} far {hf}, farmhand near {gn} far {gf}")
    expect_equal(hn, 1, "the watered turnip grew a day on the host")
    expect_equal(hf, 0, "the turnip out of reach did not")
    expect_equal((gn, gf), (hn, hf), "the farmhand's turnips match the host's")
