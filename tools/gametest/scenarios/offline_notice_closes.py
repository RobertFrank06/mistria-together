"""The host stops hosting and hosts again: the farmhand's "The host is gone"
notice goes away once it is back on the farm."""
from gametest import expect, until

NAME = "offline_notice_closes"
TAGS = ("farmhand", "menu")
PLAYERS = 2
SETUP = "farm"


def notice(g):
    return g.cmd({"cmd": "offline_notice"})["popup"]


def run(session):
    session.connect()
    host, guest = session.host, session.guests[0]
    applied = guest.state()["sync"]["applied"]
    host.cmd({"cmd": "session_off"})
    until(lambda: notice(guest), "the notice that the host is gone", 60)
    host.cmd({"cmd": "session_host"})
    guest.wait(lambda s: s.get("online") and (s.get("sync") or {}).get("adopted"), "the farmhand is back", 90)
    until(lambda: not notice(guest), "the notice to go", 10)
    expect(guest.state()["online"], f"back on the farm ({applied} worlds loaded before)")
