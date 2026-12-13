"""A date photo already hung when a player joins: the world snapshot holds the
object with the host's own index into its list of photos, so the host sends
each hung photo again with its picture (`dp`) once the snapshot is applied. The
host has two photos, the hung one is the second; the farmhand has none. (An
apiary stands in for the wall object, see `date_photo_shared`.)"""
from gametest import FARM_ROOM, FARM_X, FARM_Y, expect_equal, join_farmhand, settle, until

NAME = "date_photo_join"
TAGS = ("items", "farmhand")
PLAYERS = 2
SETUP = "farm"


def run(session):
    host, guest = session.host, session.guests[0]
    host.cmd({"cmd": "session_host"})
    host.wait(lambda s: s.get("online"), "host online", 40)
    host.cmd({"cmd": "photo_make", "photo": "first-picture"})
    idx = host.cmd({"cmd": "photo_make", "photo": "second-picture"})["index"]
    spot = host.cmd({"cmd": "place_free", "object": "apiary"})
    x, y = spot["x"], spot["y"]
    host.cmd({"cmd": "photo_hang", "x": x, "y": y, "index": idx})
    join_farmhand(session, guest, "Mia")
    guest.cmd({"cmd": "tp", "room": FARM_ROOM, "x": FARM_X, "y": FARM_Y})
    settle(guest, 30)
    until(lambda: _shows(guest, x, y) == "second-picture", "the farmhand to show the host's second picture", 40)
    expect_equal(_shows(guest, x, y), "second-picture", "the farmhand's copy shows the hung picture")


def _shows(g, x, y):
    try:
        return g.cmd({"cmd": "photo_at", "x": x, "y": y})["photo"]
    except Exception:
        return None
