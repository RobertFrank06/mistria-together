"""H4 of the 1.2.2 review (git history of REVIEW.md): an item dropped while another player is in a different room,
and picked up again, must not reappear for that player when they come back."""
import time

from gametest import FARM_ROOM, FARM_X, FARM_Y, expect, settle, until

NAME = "items_no_duplicate"
TAGS = ("items",)
PLAYERS = 2
SETUP = "farm"


def run(session):
    session.connect()
    host, guest = session.host, session.guests[0]
    farm_loc = guest.state().get("loc")
    # The guest leaves the farm.
    guest.cmd({"cmd": "tp", "room": "player_home", "x": 100, "y": 100})
    guest.wait(lambda s: s.get("loc") != farm_loc, "guest left the farm", 30)
    time.sleep(2)
    # The host drops an item on the farm and takes it back.
    host.cmd({"cmd": "drop"})
    until(lambda: any(i["gid"] for i in host.cmd({"cmd": "items_near"})["items"]), "the dropped item to be tagged")
    time.sleep(1)
    host.cmd({"cmd": "pickup_nearest"})
    until(lambda: not host.cmd({"cmd": "items_near"})["items"], "the item to be picked up")
    time.sleep(1)
    expect(not host.cmd({"cmd": "items_near"})["items"], "the host has picked the item up again")
    # The guest comes back: nothing may be lying there.
    guest.cmd({"cmd": "tp", "room": FARM_ROOM, "x": FARM_X, "y": FARM_Y})
    guest.wait(lambda s: s.get("loc") == farm_loc, "guest back on the farm", 30)
    settle(guest, 30)
    time.sleep(3)   # nothing must appear
    expect(not guest.cmd({"cmd": "items_near"})["items"], "no copy of the item appeared for the returning guest")
    expect(not host.cmd({"cmd": "items_near"})["items"], "and none on the host either")
