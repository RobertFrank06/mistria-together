"""Fire and fruit trees: the game's setting "can burn fruit trees" decides
whether fire hurts them (Chop.gml:60, read in the burning player's game).
The farm's trees are shared, so the proposed rule (docs/MECHANICS.md, "Fire
burns fruit trees"; TODO.md section 3) is that the host's setting counts. The
host turns it off, the farmhand leaves it on and burns an apple tree on the
shared farm (the call the fire makes each frame it touches a tree). Under
the proposed rule the tree stays. Control: with the farmhand's setting off
too, their fire does not hurt it. Fails today, as expected."""
from gametest import FARM_X, FARM_Y, expect, until

NAME = "fire_fruit_tree_setting"
TAGS = ("sync",)
PLAYERS = 2
SETUP = "farm"
TREE = "tree_apple"


def at(g, x, y):
    return g.cmd({"cmd": "object_at", "x": x, "y": y})["object"]


def run(session):
    session.connect()
    host, guest = session.host, session.guests[0]
    # Clear a patch below the host, put the tree, and find a cell it fills
    # (a tree does not fill its root cell, AGENTS.md).
    bx, by = FARM_X // 8 - 4, FARM_Y // 8 + 6
    for xx in range(bx - 2, bx + 10):
        for yy in range(by - 6, by + 6):
            if at(host, xx, yy):
                host.cmd({"cmd": "erase", "x": xx, "y": yy})
    host.cmd({"cmd": "put", "x": bx, "y": by, "object": TREE})
    cells = [(xx, yy) for xx in range(bx - 2, bx + 10) for yy in range(by - 6, by + 6) if at(host, xx, yy) == TREE]
    expect(cells, "an apple tree on the host's farm")
    x, y = cells[len(cells) // 2]
    until(lambda: at(guest, x, y) == TREE, "the farmhand to have the tree", 15)
    host.cmd({"cmd": "setting", "key": "can_burn_fruit_trees", "value": False})
    guest.cmd({"cmd": "setting", "key": "can_burn_fruit_trees", "value": False})
    b = guest.cmd({"cmd": "burn", "x": x, "y": y, "n": 5000})
    expect(b["calls"] == 5000 and at(guest, x, y) == TREE,
           f"control: with both settings off the fire does not hurt it ({b})")
    guest.cmd({"cmd": "setting", "key": "can_burn_fruit_trees", "value": True})
    b = guest.cmd({"cmd": "burn", "x": x, "y": y, "n": 20000})
    g = at(guest, x, y)
    print(f"    with the farmhand's setting on: {b}, the farmhand's farm has {g!r} there")
    expect(g != TREE, "with their setting on, the farmhand's fire burns it in their game")
    try:
        until(lambda: at(host, x, y) != TREE, "the host's tree to change", 10)
    except Exception:
        pass
    h = at(host, x, y)
    print(f"    the host's farm has {h!r} there")
    expect(h == TREE, "the host's setting (off) counts: the apple tree stays on the shared farm")
