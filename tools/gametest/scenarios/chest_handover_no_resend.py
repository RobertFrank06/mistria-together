"""The farmhand changes the shipping bin, goes into its house, and the host
opens the bin: the farmhand's game does not send its old view of the bin again
from the house, over what the host is doing in it."""
import time

from gametest import FARM_ROOM, FARM_X, FARM_Y, expect_equal, teleport, until
from gametest.scenarios._night import go_home
from gametest.scenarios._wallet import bin_baselined

NAME = "chest_handover_no_resend"
TAGS = ("sync", "items")
PLAYERS = 2
SETUP = "farm"


def run(session):
    session.connect()
    host, guest = session.host, session.guests[0]
    bin_baselined(session.all)
    go_home([guest])
    time.sleep(4)       # it remembers the farm's chests as seen from the house
    teleport([guest], FARM_ROOM, FARM_X, FARM_Y)
    bin_baselined([guest])
    guest.cmd({"cmd": "bin_put", "count": 4})
    want = guest.cmd({"cmd": "bin_value"})["value"]
    until(lambda: host.cmd({"cmd": "bin_value"})["value"] == want, "the host to see the four", 20)
    time.sleep(2)
    sent = guest.cmd({"cmd": "bin_info"})["sent"]
    go_home([guest])
    time.sleep(8)
    expect_equal(guest.cmd({"cmd": "bin_info"})["sent"], sent, "nothing is sent again from the house")
