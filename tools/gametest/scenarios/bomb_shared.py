"""A player throws a Clod Bomb (a monster drop) at a rock on the farm. The
explosion breaks grid objects as a tool does (TarballBuilder with pick, chop
and destroy), so the rock must be gone for the other player too."""
from gametest import expect, until

NAME = "bomb_shared"
TAGS = ("sync",)
PLAYERS = 2
SETUP = "farm"


def at(g, x, y):
    return g.cmd({"cmd": "object_at", "x": x, "y": y})["object"]


def run(session):
    session.connect()
    host, guest = session.host, session.guests[0]
    p = host.cmd({"cmd": "place_free", "object": "small_rock_stone_one"})
    x, y = p["x"], p["y"]
    until(lambda: at(guest, x, y) == "small_rock_stone_one", "the farmhand to have the rock", 15)
    expect(at(host, x, y) == "small_rock_stone_one", "a rock on both farms")
    guest.cmd({"cmd": "bomb_at", "x": x, "y": y})
    until(lambda: at(guest, x, y) == "", "the farmhand's bomb to break the rock", 15)
    expect(True, "the farmhand's bomb broke the rock")
    until(lambda: at(host, x, y) == "", "the rock to be gone on the host", 20)
    expect(True, "the rock is gone for the host too")
