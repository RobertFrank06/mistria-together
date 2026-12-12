"""Two players and one townsperson: Stardew allows one player per villager. Each
game has its own townsfolk, so the mod keeps who is engaged or married to
whom: every player sends its fiances and spouses (`ms`), and the romance
choice in a conversation is locked for a townsperson another online player
has (`dialogue.romance_prompt_guard`, decision 2 in docs/MECHANICS.md). The
host proposes to Juniper; the farmhand's romance choice with her is refused
(the host's own is not: she is the host's)."""
from gametest import expect, until

NAME = "marry_same_townsperson"
TAGS = ("progress",)
PLAYERS = 2
SETUP = "farm"


def allowed(g):
    return g.cmd({"cmd": "romance_allowed"})["allowed"]


def run(session):
    session.connect()
    host, guest = session.host, session.guests[0]
    expect(allowed(guest) and allowed(host), "before any proposal both may choose the romance option")
    h = host.cmd({"cmd": "propose"})
    expect(h["wedding"] is not None, "the host is engaged to Juniper")
    until(lambda: not allowed(guest), "the farmhand's romance choice with Juniper to be locked", 15)
    expect(allowed(host), "the host's own romance choice with Juniper stays open")
