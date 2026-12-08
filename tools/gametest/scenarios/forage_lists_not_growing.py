"""X58: applying another snapshot must not add a second copy of every room's
forage and dig-site positions to the guest's lists."""
import time

from gametest import expect_equal

NAME = "forage_lists_not_growing"
TAGS = ("sync",)
PLAYERS = 2
SETUP = "farm"


def run(session):
    session.connect()
    host, guest = session.host, session.guests[0]
    time.sleep(4)
    player = guest.state()["self_id"]
    first = guest.cmd({"cmd": "forage_lists"})
    guest.cmd({"cmd": "session_off"})
    host.wait(lambda s: len(s.get("peers", [])) == 0, "guest gone", 20)
    guest.cmd({"cmd": "session_join", "addr": "127.0.0.1"})
    guest.wait(lambda s: s.get("online") and s.get("self_id") != player and (s.get("sync") or {}).get("adopted"), "the second snapshot applied", 90)
    time.sleep(3)
    second = guest.cmd({"cmd": "forage_lists"})
    expect_equal(second["forage"], first["forage"], "forage positions after the second snapshot")
    expect_equal(second["dig"], first["dig"], "dig-site positions after the second snapshot")
