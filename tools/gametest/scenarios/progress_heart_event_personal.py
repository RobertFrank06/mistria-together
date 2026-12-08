"""X51: the host seeing a heart event must not mark it seen for a farmhand."""
import time

from gametest import expect

NAME = "progress_heart_event_personal"
TAGS = ("progress",)
PLAYERS = 2
SETUP = "farm"


def run(session):
    session.connect()
    host, guest = session.host, session.guests[0]
    before = host.cmd({"cmd": "scene_seen", "id": "eiland_eight_hearts"})["mods"]
    host.cmd({"cmd": "scene_mark", "id": "eiland_eight_hearts"})
    seen = host.cmd({"cmd": "scene_seen", "id": "eiland_eight_hearts"})
    expect(seen["seen"] and seen["mods"] > before, f"the host has the scene and a world mod it opens ({before} -> {seen['mods']})")
    time.sleep(10)
    expect(not guest.cmd({"cmd": "scene_seen", "id": "eiland_eight_hearts"})["seen"],
           "the farmhand's own scene history stays free of it")
