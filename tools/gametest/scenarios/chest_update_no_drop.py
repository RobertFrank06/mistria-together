"""X57: a change to a chest or the bin made by someone else drops nothing on the floor."""
import time

from gametest import expect, expect_equal, until
from gametest.scenarios._wallet import bin_baselined

NAME = "chest_update_no_drop"
TAGS = ("sync", "items")
PLAYERS = 2
SETUP = "farm"


def loose(player):
    return len(player.cmd({"cmd": "items_near"})["items"])


def run(session):
    session.connect()
    host, guest = session.host, session.guests[0]
    bin_baselined(session.all)
    for adder, other in ((guest, host), (host, guest)):
        same = lambda: other.cmd({"cmd": "bin_value"})["value"] == adder.cmd({"cmd": "bin_value"})["value"]
        adder.cmd({"cmd": "bin_put", "count": 5})
        until(same, f"{other.name} to see the first update", 15)
        adder.cmd({"cmd": "bin_put", "count": 3})
        until(same, f"{other.name} to see the second update", 15)
        time.sleep(1.5)   # a dropped copy would show right after the update
        expect_equal(other.cmd({"cmd": "bin_value"})["value"], adder.cmd({"cmd": "bin_value"})["value"],
                     f"{other.name} sees what {adder.name} put in the bin")
        expect(loose(other) == 0, f"nothing lies on {other.name}'s floor after the updates")
        expect(loose(adder) == 0, f"nothing lies on {adder.name}'s floor after the updates")
