"""The Growth spell levels up the crops, grass, trees and bushes in the 3x3
tiles around the caster's tile (Spells.gml); a crop then grows one stage at
a time to full on a timer (`level_up_crop`). On the shared farm the farmhand
casts it among turnips: every turnip in reach must grow, and the host must
see the same stages, sent like any other change to farm objects
(docs/MECHANICS.md, "Growth spell").

The cast's area is cleared first: grass beside fresh crops makes the game's
`level_up_grass` write a cell it cannot, which throws and ends the cast for
the rest (seen in a single game with no session too, so not the mod)."""
import time

from gametest import expect, expect_equal, teleport, until

NAME = "growth_spell_shared"
TAGS = ("sync",)
PLAYERS = 2
SETUP = "farm"
PX, PY = 800, 800


def stage(g, c):
    return g.cmd({"cmd": "crop_get", "x": c[0], "y": c[1]})["stage"]


def stages(g, crops):
    return [stage(g, c) for c in crops]


def run(session):
    session.connect()
    host, guest = session.host, session.guests[0]
    teleport([guest, host], "farm", PX, PY)
    s = guest.state()
    # The cast's centre as Spells.gml computes it: the caster's 16 px tile.
    tx, ty = ((int(s["x"]) // 16) * 16) // 8, ((int(s["y"]) // 16) * 16) // 8
    # Clear the cast's area first: the game's grass growth beside fresh
    # crops writes a cell it cannot and throws (`level_up_grass`, a single
    # game with no session too), which ends the cast for the rest.
    for x in range(tx - 2, tx + 4):
        for y in range(ty - 2, ty + 4):
            if guest.cmd({"cmd": "object_at", "x": x, "y": y})["object"]:
                guest.cmd({"cmd": "erase", "x": x, "y": y})
    crops = []
    for dx in (-2, 0, 2):
        for dy in (-2, 0, 2):
            c = (tx + dx, ty + dy)
            guest.cmd({"cmd": "till", "x": c[0], "y": c[1]})
            if guest.cmd({"cmd": "plant", "x": c[0], "y": c[1]})["planted"]:
                crops.append(c)
            else:
                print(f"    not planted at {c}: {guest.cmd({'cmd': 'object_at', 'x': c[0], 'y': c[1]})}")
    print(f"    caster at {s['x']:.0f},{s['y']:.0f}: turnips at {crops}")
    expect(len(crops) >= 8, f"turnips planted around the farmhand ({crops})")
    until(lambda: all(stage(host, c) == 0 for c in crops), "the host to have the new turnips", 15)
    r = guest.cmd({"cmd": "spell", "name": "growth"})
    print(f"    cast: {r}")
    expect(r["cast"], f"the farmhand cast Growth ({r})")
    # Wait until the growth timers have run out (two equal reads in a row).
    prev, end = None, time.time() + 30
    while time.time() < end:
        cur = stages(guest, crops)
        if cur == prev:
            break
        prev = cur
        time.sleep(1.5)
    grown = stages(guest, crops)
    print(f"    farmhand's turnips after the spell: {grown}")
    expect(all(st > 0 for st in grown), f"every turnip in reach grew ({grown})")
    until(lambda: stages(host, crops) == grown, f"the host to see the same stages ({grown})", 20)
    expect_equal(stages(host, crops), grown, "the same stages on both")
