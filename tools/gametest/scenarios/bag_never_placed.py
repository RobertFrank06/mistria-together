"""The connection drops after the host sent a farmhand its bag and before it was put in
place: the next time it is sent again, and not replaced by what the farmhand has."""
from gametest import expect_equal, settle, until

NAME = "bag_never_placed"
TAGS = ("farmhand", "items")
PLAYERS = 2
BAG = {"cmd": "bag_count", "item": "turnip"}


def run(session):
    session.connect()
    host, guest = session.all
    settle(guest)
    guest.cmd({"cmd": "give", "item": "turnip", "count": 5})
    until(lambda: host.cmd({"cmd": "bag_known", "item": "turnip"})["n"] == 5, "the host to know the bag", 15)
    guest.stop_companion()
    guest.wait(lambda s: not s.get("online"), "the connection to be gone", 30)
    guest.cmd({"cmd": "bag_unplaced"})
    expect_equal(guest.cmd(BAG)["n"], 0, "an old bag")
    guest.restart_companion()
    guest.wait(lambda s: s.get("online") and (s.get("sync") or {}).get("adopted"), "the farmhand to be back", 60)
    settle(guest)
    until(lambda: guest.cmd(BAG)["n"] == 5, "the bag from the host", 15)
    expect_equal(host.cmd({"cmd": "bag_known", "item": "turnip"})["n"], 5, "and the host still has it")
