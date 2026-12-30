"""The ribbon an animal won a farmhand at the Animal Festival is the animal's: the host
has it too, and it is still there the next morning."""
import time

from gametest import expect_equal, until
from gametest.scenarios.animal_products import night

NAME = "animal_ribbon"
TAGS = ("animals",)
PLAYERS = 2
SETUP = "farm"
R = {"cmd": "animal_ribbon"}


def run(session):
    session.connect()
    host, guest = session.host, session.guests[0]
    host.cmd({"cmd": "animal_add"})
    night(session)      # the farmhand gets the coop with the morning
    time.sleep(2)       # the mod looks at the animals once a second
    guest.cmd({**R, "tier": 2})
    until(lambda: host.cmd(R)["tier"] == 2, "the host to see the ribbon", 10)
    night(session)
    expect_equal([g.cmd(R)["tier"] for g in session.all], [2, 2], "still there in the morning")
