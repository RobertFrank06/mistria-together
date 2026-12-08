"""X57: a change to a chest or the bin made by someone else drops nothing on the floor."""
import time

from gametest import expect, expect_equal

NAME = "chest_update_no_drop"
TAGS = ("sync", "items")
PLAYERS = 2
SETUP = "farm"


def loose(player):
    return len(player.cmd({"cmd": "items_near"})["items"])


def run(session):
    session.connect()
    host, guest = session.host, session.guests[0]
    time.sleep(5)   # let the storage scan baseline the bin first
    for adder, other in ((guest, host), (host, guest)):
        adder.cmd({"cmd": "bin_put", "count": 5})
        time.sleep(5)
        adder.cmd({"cmd": "bin_put", "count": 3})
        time.sleep(5)
        expect_equal(other.cmd({"cmd": "bin_value"})["value"], adder.cmd({"cmd": "bin_value"})["value"],
                     f"{other.name} sees what {adder.name} put in the bin")
        expect(loose(other) == 0, f"nothing lies on {other.name}'s floor after the updates")
        expect(loose(adder) == 0, f"nothing lies on {adder.name}'s floor after the updates")
