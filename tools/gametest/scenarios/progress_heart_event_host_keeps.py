"""The other way round of progress_heart_event_personal: a farmhand's heart
event does not mark the host's own as seen."""
import time

from gametest import expect

NAME = "progress_heart_event_host_keeps"
TAGS = ("progress",)
PLAYERS = 2
SETUP = "farm"


def run(session):
    session.connect()
    host, guest = session.host, session.guests[0]
    time.sleep(3)
    guest.cmd({"cmd": "scene_mark", "id": "eiland_eight_hearts"})
    time.sleep(8)
    expect(guest.cmd({"cmd": "scene_seen", "id": "eiland_eight_hearts"})["seen"], "the farmhand has seen it")
    expect(not host.cmd({"cmd": "scene_seen", "id": "eiland_eight_hearts"})["seen"], "the host can still play its own")
