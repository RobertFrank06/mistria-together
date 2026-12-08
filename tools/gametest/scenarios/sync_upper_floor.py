"""X47: the second floor the host bought is in the guest's copy of the house."""
import time

from gametest import expect, until

NAME = "sync_upper_floor"
TAGS = ("sync",)
PLAYERS = 2
SETUP = "farm"


def run(session):
    session.connect()
    host, guest = session.host, session.guests[0]
    expect(not guest.cmd({"cmd": "upper_floor"})["upper_floor"], "the guest starts without a second floor")
    host.cmd({"cmd": "upper_floor", "set": True})
    time.sleep(1)
    guest.cmd({"cmd": "resync"})
    until(lambda: guest.cmd({"cmd": "upper_floor"})["upper_floor"], "the guest to get the second floor with the next snapshot", 40)
    expect(guest.cmd({"cmd": "upper_floor"})["upper_floor"], "the guest has the second floor")
