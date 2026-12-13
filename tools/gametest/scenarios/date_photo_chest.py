"""A date photo card put in a chest keeps its picture for the other player:
the chest's contents travel in the object message (`iv`), the card packs its
picture (`dpp`), and the receiver points it at its own entry. The farmhand
puts a card in a chest the host placed; the host's own list has another photo
first."""
from gametest import expect_equal, until

NAME = "date_photo_chest"
TAGS = ("items", "sync", "farmhand")
PLAYERS = 2
SETUP = "farm"


def run(session):
    session.connect()
    host, guest = session.host, session.guests[0]
    chest = host.cmd({"cmd": "twin_chest"})   # a wooden chest on a free cell of the farm
    x, y = chest["x"], chest["y"]
    until(lambda: _photos(guest, x, y) == [], "the farmhand to have the chest", 30)
    host.cmd({"cmd": "photo_make", "photo": "host-picture"})
    idx = guest.cmd({"cmd": "photo_make", "photo": "guest-picture"})["index"]
    guest.cmd({"cmd": "photo_chest_put", "x": x, "y": y, "index": idx})
    until(lambda: _photos(host, x, y) == ["guest-picture"], "the host's chest to hold the farmhand's card", 30)
    expect_equal(_photos(host, x, y), ["guest-picture"], "the host's copy of the card shows the farmhand's picture")


def _photos(g, x, y):
    try:
        return g.cmd({"cmd": "photo_chest_get", "x": x, "y": y})["photos"]
    except Exception:
        return None
