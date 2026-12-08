"""X36: a world unlock the guest makes reaches the host and the other players."""
import time

from gametest import expect

NAME = "progress_unlock_by_guest"
TAGS = ("progress",)
PLAYERS = 2
SETUP = "farm"


def run(session):
    session.connect()
    host, guest = session.host, session.guests[0]
    expect(not host.cmd({"cmd": "wm_state", "i": 2})["on"], "world mod 2 starts locked on the host")
    guest.cmd({"cmd": "wm_enable", "i": 2})
    deadline = time.time() + 20
    while time.time() < deadline and not host.cmd({"cmd": "wm_state", "i": 2})["on"]:
        time.sleep(1)
    expect(host.cmd({"cmd": "wm_state", "i": 2})["on"], "the host has the guest's unlock")
