"""X23: a guest entering the farm gets the items lying there even when the host
is in another room."""
import time

from gametest import FARM_ROOM, FARM_X, FARM_Y, expect_equal, until

NAME = "items_host_away"
TAGS = ("items",)
PLAYERS = 2
SETUP = "farm"


def run(session):
    session.connect()
    host, guest = session.host, session.guests[0]
    farm_loc = host.state().get("loc")
    guest.cmd({"cmd": "tp", "room": "player_home", "x": 100, "y": 100})
    guest.wait(lambda s: s.get("loc") != farm_loc, "guest in its house", 30)
    host.cmd({"cmd": "drop"})
    until(lambda: any(i["gid"] for i in host.cmd({"cmd": "items_near"})["items"]), "the dropped item to be tagged")
    host.cmd({"cmd": "tp", "room": "player_home", "x": 100, "y": 100})
    host.wait(lambda s: s.get("loc") != farm_loc, "host in its house", 30)
    time.sleep(2)
    guest.cmd({"cmd": "tp", "room": FARM_ROOM, "x": FARM_X, "y": FARM_Y})
    guest.wait(lambda s: s.get("loc") == farm_loc, "guest on the farm", 30)
    until(lambda: len(guest.cmd({"cmd": "items_near"})["items"]) > 0, "the guest to see the item", 15)
    g = guest.cmd({"cmd": "items_near"})["items"]
    expect_equal(len(g), 1, f"one item on the guest's ground ({g})")
    expect_equal(bool(g[0]["gid"]), True, "and it is tagged")
