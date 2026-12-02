"""A scene clears the room's loose items; they come back from the host's list."""
import time

from gametest import expect, until

NAME = "scene_items_survive"
TAGS = ("scene",)
QUICK = True
PLAYERS = 2
SETUP = "farm"


def run(session):
    session.connect()
    host, guest = session.host, session.guests[0]
    guest.cmd({"cmd": "drop"})
    until(lambda: len(host.cmd({"cmd": "items_near"})["items"]) == 1, "the dropped item to reach the host")
    expect(len(host.cmd({"cmd": "items_near"})["items"]) == 1, "the item is on the ground for both")
    guest.cmd({"cmd": "scene_flag", "on": True})
    guest.cmd({"cmd": "items_clear"})
    time.sleep(1)
    expect(len(guest.cmd({"cmd": "items_near"})["items"]) == 0, "the scene cleared the guest's loose items")
    guest.cmd({"cmd": "scene_flag", "on": False})
    until(lambda: len(guest.cmd({"cmd": "items_near"})["items"]) == 1, "the item to come back for the guest", 30)
    expect(len(guest.cmd({"cmd": "items_near"})["items"]) == 1, "the item is back for the guest")
    expect(len(host.cmd({"cmd": "items_near"})["items"]) == 1, "and still there for the host")
