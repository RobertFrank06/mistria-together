"""X59: a change to a chest made while standing in another room reaches the others."""
import time

from gametest import expect_equal, until
from gametest.scenarios._night import go_home
from gametest.scenarios._wallet import bin_baselined

NAME = "chest_change_far_room"
TAGS = ("sync", "items")
PLAYERS = 2
SETUP = "farm"


def run(session):
    session.connect()
    host, guest = session.host, session.guests[0]
    bin_baselined(session.all)   # the storage sweep takes a baseline of every chest first
    go_home([guest])
    time.sleep(4)   # and of the farm's chests seen from the house
    guest.cmd({"cmd": "bin_put", "count": 4})
    want = guest.cmd({"cmd": "bin_value"})["value"]
    until(lambda: host.cmd({"cmd": "bin_value"})["value"] == want, "the host to see the chest change made in the house", 30)
    expect_equal(host.cmd({"cmd": "bin_value"})["value"], want, "the host has the guest's change")
