"""A peer's game-level hello can carry any name; the host keeps at most 32
characters of it, as the companion does for the first hello."""
from gametest import expect_equal, until

NAME = "peer_name_clamped"
TAGS = ("farmhand",)
PLAYERS = 2
SETUP = "farm"


def run(session):
    session.connect()
    host, guest = session.host, session.guests[0]
    guest.cmd({"cmd": "send_raw", "to": -1, "d": {"t": "hi", "name": "N" * 500}})
    until(lambda: len(host.state()["peers"][0]["name"]) >= 32, "the host to take the new name", 20, step=1)
    expect_equal(len(host.state()["peers"][0]["name"]), 32, "the stored name length")
