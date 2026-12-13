"""H4 of the 1.2.2 review (git history of REVIEW.md), the part the mod does not control: a player drops an item,
leaves the room and comes back. Exactly one copy must be on the ground."""
import time

from gametest import FARM_ROOM, FARM_X, FARM_Y, expect_equal, settle, until

NAME = "items_leave_return"
TAGS = ("items",)
PLAYERS = 2
SETUP = "farm"


def run(session):
    session.connect()
    host, guest = session.host, session.guests[0]
    farm_loc = host.state().get("loc")
    host.cmd({"cmd": "drop"})
    until(lambda: any(i["gid"] for i in host.cmd({"cmd": "items_near"})["items"]), "the dropped item to be tagged")
    expect_equal(len(host.cmd({"cmd": "items_near"})["items"]), 1, "one item on the ground before leaving")
    # The dropping player leaves the room and comes back.
    host.cmd({"cmd": "tp", "room": "player_home", "x": 100, "y": 100})
    host.wait(lambda s: s.get("loc") != farm_loc, "host left the farm", 30)
    time.sleep(2)
    host.cmd({"cmd": "tp", "room": FARM_ROOM, "x": FARM_X, "y": FARM_Y})
    host.wait(lambda s: s.get("loc") == farm_loc, "host back on the farm", 30)
    settle(host, 30)
    time.sleep(2)   # the restored items settle
    h = host.cmd({"cmd": "items_near"})["items"]
    g = guest.cmd({"cmd": "items_near"})["items"]
    print("items after return: host", h, "guest", g)
    expect_equal(len(h), 1, f"exactly one item on the host's ground after returning ({h})")
    expect_equal(len(g), 1, f"and one on the guest's ({g})")

    # The same for a farmhand's drop: its game moves the item aside when it
    # leaves, restores it untagged when it comes back; the host's copy of the
    # item must stay the only one anywhere.
    guest.cmd({"cmd": "drop"})
    until(lambda: len(guest.cmd({"cmd": "items_near"})["items"]) == 2, "the farmhand's drop to appear", 20)
    until(lambda: len(host.cmd({"cmd": "items_near"})["items"]) == 2, "the host to see it", 20)
    guest.cmd({"cmd": "tp", "room": "player_home", "x": 100, "y": 100})
    guest.wait(lambda s: s.get("loc") != farm_loc, "farmhand left the farm", 30)
    time.sleep(2)
    guest.cmd({"cmd": "tp", "room": FARM_ROOM, "x": FARM_X, "y": FARM_Y})
    guest.wait(lambda s: s.get("loc") == farm_loc, "farmhand back on the farm", 30)
    settle(guest, 30)
    time.sleep(2)
    h = host.cmd({"cmd": "items_near"})["items"]
    g = guest.cmd({"cmd": "items_near"})["items"]
    print("after the farmhand's return: host", h, "guest", g)
    expect_equal(len(h), 2, f"two items on the host's ground ({h})")
    expect_equal(len(g), 2, f"and two on the farmhand's ({g})")
