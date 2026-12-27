"""The host opens the mines (scene unlocking_the_mines_pt_2 takes the
blocked door out of the Narrows): the farmhand's door is gone too, at once
or by the next morning, and stays gone."""
import time

from gametest import expect, settle, until
from gametest.scenarios._night import cal, finish_night, go_home

NAME = "mines_door_shared"
TAGS = ("sync", "progress", "mines")
PLAYERS = 2
SETUP = "farm"
DOOR = {"cmd": "object_in", "location": "narrows", "object": "mines_blocked_door"}


def run(session):
    session.connect()
    host, guest = session.host, session.guests[0]
    expect(host.cmd(DOOR)["count"] > 0 and guest.cmd(DOOR)["count"] > 0, "both start with the door")
    host.cmd({"cmd": "scene_mark", "id": "unlocking_the_mines_pt_2"})
    host.cmd({"cmd": "scene_removals", "id": "unlocking_the_mines_pt_2"})
    time.sleep(8)
    expect(host.cmd(DOOR)["count"] == 0, "the host's door is gone")
    print(f"    the same day the farmhand has {guest.cmd(DOOR)['count']} door(s)")
    go_home(session.all)
    c0 = cal(host)
    for g in session.all:
        g.cmd({"cmd": "bed", "action": "sleep"})
    finish_night(session.all, c0)
    for g in session.all:
        settle(g, 60)
    # With the host's world, which can come a moment after the morning.
    until(lambda: guest.cmd(DOOR)["count"] == 0, "the farmhand's door to be gone the next morning", 20)
    expect(host.cmd(DOOR)["count"] == 0, "the host's door stays gone")
