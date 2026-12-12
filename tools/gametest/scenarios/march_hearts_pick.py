"""March's 8-heart event plays on the farm and breaks the object at farm
cell (28, 40) with a gold pickaxe (`__pick_node`, march_eight_hearts.mist,
in `ari_swing` partway through). The scene is the farmhand's own story, but
the rock is on the shared farm: a node broken while the scene runs must be
gone for the host too (docs/MECHANICS.md, "World changes inside personal
scenes").

The scene cannot be clicked through by the rig: its textbox asserts
(TextboxMenu.gml:979, "Hidden -> Hidden") in a single game with no session
too. So the farmhand starts the scene, the same `pick_node` call runs while
it plays (dev `pick`), and the scene is skipped the game's way."""
from gametest import expect, until

NAME = "march_hearts_pick"
TAGS = ("scene", "sync")
PLAYERS = 2
SETUP = "farm"
X, Y = 28, 40
ROCK = "small_rock_stone_one"
SCENE = "march_eight_hearts"


def at(g):
    return g.cmd({"cmd": "object_at", "x": X, "y": Y})["object"]


def scene(g):
    return g.cmd({"cmd": "quest", "id": "-"})["scene"]


def run(session):
    session.connect()
    host, guest = session.host, session.guests[0]
    if at(host):
        host.cmd({"cmd": "erase", "x": X, "y": Y})
    host.cmd({"cmd": "put", "x": X, "y": Y, "object": ROCK})
    expect(at(host) == ROCK, "a rock at the scene's spot on the host's farm")
    until(lambda: at(guest) == ROCK, "the farmhand to have the rock", 15)
    guest.cmd({"cmd": "scene_play", "id": SCENE})
    until(lambda: scene(guest), "the farmhand's scene to start", 30)
    guest.cmd({"cmd": "pick", "x": X, "y": Y})
    expect(scene(guest), "the scene is still playing when the rock is picked")
    until(lambda: at(guest) == "", "the rock to break in the farmhand's game", 10)
    until(lambda: at(host) == "", "the rock to be gone on the host too", 20)
    expect(True, "a rock broken inside the farmhand's scene is gone for the host")
    guest.cmd({"cmd": "scene_skip"})
    until(lambda: not scene(guest), "the scene to end", 30)
    expect(at(host) == at(guest) == "", "the same farm after the scene")
