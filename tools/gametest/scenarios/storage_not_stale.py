"""X58: after joining, the guest's list of chests holds only chests that exist."""
import time

from gametest import expect_equal

NAME = "storage_not_stale"
TAGS = ("sync", "items")
PLAYERS = 2
SETUP = "farm"


def run(session):
    session.connect()
    host, guest = session.host, session.guests[0]
    time.sleep(5)
    for p in session.all:
        expect_equal(p.cmd({"cmd": "storage_stale"})["stale"], 0, f"{p.name} has no stale chest in its list")
