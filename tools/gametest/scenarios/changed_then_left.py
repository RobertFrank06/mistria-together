"""What changes far from the player just before they walk out is told to the others too
(only what is near is looked at every frame): soil, an object put, an object gone."""
from gametest import expect, expect_equal, settle, until

NAME = "changed_then_left"
TAGS = ("sync",)
PLAYERS = 2
SETUP = "farm"


def spot(g, x, y):
    """Whether grass can be put at both places used below, tried in this game."""
    ok = True
    for cy in (y + 2, y + 8):
        for dx in range(2):
            for dy in range(-2, 2):
                if g.cmd({"cmd": "root_here", "x": x + dx, "y": cy + dy})["object"]:
                    g.cmd({"cmd": "erase", "x": x + dx, "y": cy + dy})
        g.cmd({"cmd": "put", "x": x, "y": cy, "object": "grass_large"})
        ok = ok and g.cmd({"cmd": "object_at", "x": x, "y": cy})["object"] == "grass_large"
        if ok:
            g.cmd({"cmd": "erase", "x": x, "y": cy})
    return ok


def run(session):
    session.connect()
    s = session.host.state()
    # Farther than 12 cells: nearer ones are looked at many times a second.
    px, y = int(s["x"] // 8) // 2 * 2, int(s["y"] // 8) // 2 * 2
    x = next((px + d for d in (16, -16, 20, -20, 24, -24, 28, -28) if spot(session.host, px + d, y)), None)
    expect(x is not None, "a spot of open grass")

    def soil(g, cy):
        return [l for l in g.cmd({"cmd": "digest", "scope": "grid"})["lines"] if f"@{x},{cy}" in l]

    for i, (g, other) in enumerate((session.all, session.all[::-1])):
        cy = y + 6 * i
        g.cmd({"cmd": "put", "x": x, "y": cy + 2, "object": "grass_large"})
        until(lambda: soil(g, cy + 2) == soil(other, cy + 2) != [], "the grass in both games", 10)
        g.cmd({"cmd": "till", "x": x, "y": cy})
        g.cmd({"cmd": "plant", "x": x, "y": cy})
        g.cmd({"cmd": "erase", "x": x, "y": cy + 2})
        g.cmd({"cmd": "water", "x": x, "y": cy})
        g.cmd({"cmd": "tp", "room": "player_home", "x": 200, "y": 200})
        g.wait(lambda t: t.get("room_name") == "player_home", "in the house", 40)
        settle(g)
        until(lambda: len(soil(other, cy)) == 2 and "wet" in str(soil(other, cy)) and not soil(other, cy + 2), f"all of it to be told by {g.name}", 6)
        g.cmd({"cmd": "tp", "room": "farm", "x": s["x"], "y": s["y"]})
        g.wait(lambda t: t.get("room_name") == "farm", "back", 40)
        settle(g)
        expect_equal(soil(g, cy), soil(other, cy), "the same planted cell")
