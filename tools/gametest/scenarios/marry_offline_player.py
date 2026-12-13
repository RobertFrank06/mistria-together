"""A player who proposed and then left still holds their townsperson: the host
remembers the farmhand's fiances and keeps the romance choice with them locked
while the farmhand is offline (`ms` field `o`; decision 2 in docs/MECHANICS.md)."""
from gametest import expect, until

NAME = "marry_offline_player"
TAGS = ("progress", "farmhand")
PLAYERS = 2
SETUP = "farm"


def allowed(g):
    return g.cmd({"cmd": "romance_allowed"})["allowed"]


def run(session):
    session.connect()
    host, guest = session.host, session.guests[0]
    expect(allowed(host), "before any proposal the host may choose the romance option")
    g = guest.cmd({"cmd": "propose"})
    expect(g["wedding"] is not None, "the farmhand is engaged to Juniper")
    until(lambda: not allowed(host), "the host's romance choice to be locked", 15)
    guest.cmd({"cmd": "session_off"})
    until(lambda: host.state().get("peers") == [], "the farmhand to be gone", 20)
    expect(not allowed(host), "the host's choice stays locked while the farmhand is offline")
