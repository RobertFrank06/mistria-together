"""A date photo *item* handed to another player keeps its picture: the item
holds an index into its owner's list of photos, so a serialized item carries
the picture (`dpp`) and the receiver points it at its own entry. A farmhand
drops a photo card; the host picks the drop's item list: the photo is the
farmhand's, the host's own list has another photo first."""
from gametest import expect_equal, until

NAME = "date_photo_item"
TAGS = ("items", "farmhand")
PLAYERS = 2
SETUP = "farm"


def run(session):
    session.connect()
    host, guest = session.host, session.guests[0]
    host.cmd({"cmd": "photo_make", "photo": "host-picture"})
    idx = guest.cmd({"cmd": "photo_make", "photo": "guest-picture"})["index"]
    guest.cmd({"cmd": "photo_drop", "index": idx})
    until(lambda: _photos(host) == ["guest-picture"], "the host to see the drop's picture", 30)
    expect_equal(_photos(host), ["guest-picture"], "the host's copy of the dropped card shows the farmhand's picture")


def _photos(g):
    try:
        return g.cmd({"cmd": "photo_items"})["photos"]
    except Exception:
        return None
