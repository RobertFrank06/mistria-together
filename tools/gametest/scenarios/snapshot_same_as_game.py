"""The rooms of a snapshot, written a few columns a frame, are exactly what the
game's own save code writes for them, also when the game marks objects between
two frames."""
from gametest import expect, expect_equal

NAME = "snapshot_same_as_game"
TAGS = ("sync",)
PLAYERS = 1
SETUP = "farm"


def run(session):
    host = session.host
    out = host.cmd({"cmd": "room_compare"}, timeout=60)
    expect(out["rooms"] > 10, f"rooms compared ({out['rooms']})")
    expect_equal(out["bad"], [], "rooms that differ from the game's own")
