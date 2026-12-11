"""The Growth spell levels up the crops, grass, trees and bushes around the
caster (Spells.gml). On the shared farm the farmhand casts it next to
turnips: the host should see the same grown turnips, sent like any other
change to farm objects (docs/MECHANICS.md, "Growth spell")."""
import time

from gametest import expect, expect_equal, teleport, until

NAME = "growth_spell_shared"
TAGS = ("sync",)
PLAYERS = 2
SETUP = "farm"
PX, PY = 800, 800


def stage(g, c):
    return g.cmd({"cmd": "crop_get", "x": c[0], "y": c[1]})["stage"]


def run(session):
    session.connect()
    host, guest = session.host, session.guests[0]
    teleport([guest, host], "farm", PX, PY)
    cx, cy = (PX // 16) * 2, (PY // 16) * 2
    crops = []
    for dx, dy in ((0, 0), (2, 0), (0, 2), (2, 2), (-2, 0), (0, -2)):
        c = (cx + dx, cy + dy)
        guest.cmd({"cmd": "till", "x": c[0], "y": c[1]})
        if guest.cmd({"cmd": "plant", "x": c[0], "y": c[1]})["planted"]:
            crops.append(c)
    expect(len(crops) >= 2, f"turnips planted around the farmhand ({crops})")
    until(lambda: all(stage(host, c) == 0 for c in crops), "the host to have the new turnips", 15)
    s = guest.cmd({"cmd": "spell", "name": "growth"})
    # The cast ends with a sound chain that throws outside the spell menu
    # (the host's cast does too); the growth before it is what counts.
    print(f"    cast: {s}")
    expect(s["cast"], f"the farmhand cast Growth ({s})")
    time.sleep(1)
    grown = [stage(guest, c) for c in crops]
    expect(any(st > 0 for st in grown), f"the spell grew the farmhand's turnips ({grown})")
    until(lambda: [stage(host, c) for c in crops] == grown,
          f"the host to see the same grown turnips ({grown})", 20)
    expect_equal([stage(host, c) for c in crops], grown, "the same stages on both")
