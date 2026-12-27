"""The last holder's items arrive between a player asking for a chest and being
let in: the chest that opens is the one in the room, with those items, not the
copy they replaced (what is put into that one would be lost)."""
from gametest import expect, until

NAME = "chest_fresh_on_grant"
TAGS = ("items",)
PLAYERS = 2
SETUP = "farm"


def items(game):
    return game.cmd({"cmd": "bin_items"})["items"]


def run(session):
    session.connect()
    host, guest = session.host, session.guests[0]
    info = host.cmd({"cmd": "bin_info"})
    x, y = info["x"], info["y"]
    guest.cmd({"cmd": "chest_ask", "x": x, "y": y})
    host.cmd({"cmd": "bin_put", "count": 3})
    until(lambda: "turnip" in items(guest), "the host's turnips to reach the guest", 10)
    guest.cmd({"cmd": "chest_answer"})
    until(lambda: guest.cmd({"cmd": "chest_state"})["menu"], "the guest's chest menu to open", 10)
    now = guest.cmd({"cmd": "chest_in_room"})
    expect(now["held"], "the guest holds the chest")
    expect(now["live"], "the open chest is the one in the room")
