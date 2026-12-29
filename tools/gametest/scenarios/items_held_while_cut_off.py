"""An item lying on the farm is not picked up by a farmhand whose connection
dropped (it would be there again for the others: two of it), is picked up once
it is back, and what the farmhand drops while cut off it can take back."""
import time

from gametest import expect, expect_equal, until
from gametest.scenarios._ground import near

NAME = "items_held_while_cut_off"
TAGS = ("items", "farmhand")
PLAYERS = 2
SETUP = "farm"


def turnips(g):
    return g.cmd({"cmd": "inv_count"})["count"]


def run(session):
    session.connect()
    host, guest = session.host, session.guests[0]
    guest.cmd({"cmd": "drop"})
    until(lambda: near(guest) and near(host), "the item to lie there for both")
    time.sleep(2)
    home = guest.state()
    guest.cmd({"cmd": "session_off"})
    host.wait(lambda s: len(s.get("peers", [])) == 0, "guest gone", 20)
    item = near(guest)[0]
    guest.cmd({"cmd": "pos", "x": item["x"], "y": item["y"]})
    time.sleep(3)
    expect_equal(len(near(guest)), 1, "the item stays on the ground while cut off")

    # Its own drop, a little to the right.
    guest.cmd({"cmd": "pos", "x": home["x"], "y": home["y"] + 40})
    guest.cmd({"cmd": "drop"})
    until(lambda: len(near(guest)) == 2, "its own drop")
    own = max(near(guest), key=lambda i: i["y"])
    time.sleep(1)
    guest.cmd({"cmd": "pos", "x": own["x"], "y": own["y"]})
    until(lambda: len(near(guest)) == 1, "its own drop to be picked up again", 10)
    # The game's note on a first turnip, which pauses it.
    until(lambda: guest.cmd({"cmd": "popup_close"})["closed"], "the first-turnip note", 10)
    until(lambda: not guest.state()["paused"], "the note to close", 10)

    # Back at a distance: next to the item it would be picked up at once.
    guest.cmd({"cmd": "pos", "x": home["x"], "y": home["y"]})
    had = turnips(guest)
    guest.cmd({"cmd": "session_join", "addr": "127.0.0.1"})
    guest.wait(lambda s: (s.get("sync") or {}).get("adopted"), "back on the farm", 60)
    until(lambda: near(guest), "the item to lie there again", 20)
    item = near(guest)[0]
    guest.cmd({"cmd": "pos", "x": item["x"], "y": item["y"]})
    until(lambda: not near(guest) and not near(host), "the item to be picked up, for both", 10)
    expect_equal(turnips(guest), had + 1, "picked up once, gone for both")
