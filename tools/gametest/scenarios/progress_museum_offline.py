"""X35: a donation a guest made while it was offline reaches the host after it rejoins."""
from gametest import expect_equal

NAME = "progress_museum_offline"
TAGS = ("progress",)
PLAYERS = 2
SETUP = "farm"


def run(session):
    session.connect()
    host, guest = session.host, session.guests[0]
    m0 = host.state()["progress"]["museum"]
    guest.cmd({"cmd": "session_off"})
    host.wait(lambda s: len(s.get("peers", [])) == 0, "guest gone", 20)
    guest.cmd({"cmd": "donate"})
    guest.cmd({"cmd": "session_join", "addr": "127.0.0.1"})
    guest.wait(lambda s: (s.get("sync") or {}).get("adopted"), "back on the farm", 60)
    host.wait(lambda s: s["progress"]["museum"] == m0 + 1, "the host to learn of the offline donation", 30)
    expect_equal(host.state()["progress"]["museum"], m0 + 1, "host's museum has the offline donation")
