"""A date photo hung on a wall shows the same picture on every game. The placed
object only holds an index into its own game's list of photos, so the object
message carries the picture (`dp`) and the receiver points at its own entry
(MECHANICS.md, date photos). The farmhand has a photo the host does not. A real
photo only goes on a wall, so the test points an apiary at the photo: the
message path is the same."""
from gametest import FARM_ROOM, expect, expect_equal, until

NAME = "date_photo_shared"
TAGS = ("items", "farmhand")
PLAYERS = 2
SETUP = "farm"


def run(session):
    session.connect()
    host, guest = session.host, session.guests[0]
    # The host's own list has a different photo first, so the indexes differ.
    host.cmd({"cmd": "photo_make", "photo": "host-picture"})
    idx = guest.cmd({"cmd": "photo_make", "photo": "guest-picture"})["index"]
    spot = guest.cmd({"cmd": "place_free", "object": "apiary"})
    x, y = spot["x"], spot["y"]
    guest.cmd({"cmd": "photo_hang", "x": x, "y": y, "index": idx})
    until(lambda: _shows(host, x, y) == "guest-picture", "the host to show the farmhand's picture", 30)
    expect_equal(_shows(host, x, y), "guest-picture", "the host's copy shows the farmhand's picture")


def _shows(g, x, y):
    try:
        return g.cmd({"cmd": "photo_at", "x": x, "y": y})["photo"]
    except Exception:
        return None
