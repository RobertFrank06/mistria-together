"""L17 of the 1.2.2 review (git history of REVIEW.md): yesterday's item must not be restored from the host's list
of live items after a night. (The game itself keeps an item left behind in a
room and puts it back, untagged, when somebody returns: that is its own
behaviour, so at most that one untagged item may be there, never a tagged
ghost or a duplicate.)"""
import time

from gametest import FARM_ROOM, FARM_X, FARM_Y, expect, settle
from gametest.scenarios._night import cal, finish_night, go_home

NAME = "items_gone_after_night"
TAGS = ("items",)
PLAYERS = 2
SETUP = "farm"


def run(session):
    session.connect()
    host, guest = session.host, session.guests[0]
    farm_loc = host.state().get("loc")
    host.cmd({"cmd": "drop"})
    time.sleep(3)
    go_home(session.all)
    c0 = cal(host)
    host.cmd({"cmd": "bed", "action": "sleep"})
    guest.cmd({"cmd": "bed", "action": "sleep"})
    finish_night(session.all, c0)
    time.sleep(4)
    # Change room and come back: a stale restore would put yesterday's item back.
    for g in session.all:
        g.cmd({"cmd": "tp", "room": FARM_ROOM, "x": FARM_X, "y": FARM_Y})
        g.wait(lambda s: s.get("loc") == farm_loc, "back on the farm", 40)
    host.cmd({"cmd": "tp", "room": "player_home", "x": 100, "y": 100})
    host.wait(lambda s: s.get("loc") != farm_loc, "host left the farm", 30)
    time.sleep(2)
    host.cmd({"cmd": "tp", "room": FARM_ROOM, "x": FARM_X, "y": FARM_Y})
    host.wait(lambda s: s.get("loc") == farm_loc, "host back on the farm", 30)
    settle(host, 30)
    time.sleep(3)   # nothing must come back
    h = host.cmd({"cmd": "items_near"})["items"]
    g = guest.cmd({"cmd": "items_near"})["items"]
    expect(len(h) <= 1 and all(not i["gid"] for i in h),
           f"at most the game's own untagged copy on the host's ground, no tagged ghost ({h})")
    expect(len(g) <= 1 and all(not i["gid"] for i in g),
           f"and the same on the guest's ({g})")
