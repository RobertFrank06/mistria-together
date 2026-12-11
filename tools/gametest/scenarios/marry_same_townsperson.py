"""Two players propose to the same townsperson (Juniper). Stardew allows one
player per villager; here each game has its own townsfolk, so the second
proposal is accepted too. Documents today's behaviour (docs/MECHANICS.md
decision 4, TODO section 3): turn it around when the fix is made."""
import time

from gametest import expect

NAME = "marry_same_townsperson"
TAGS = ("progress",)
PLAYERS = 2
SETUP = "farm"


def run(session):
    session.connect()
    host, guest = session.host, session.guests[0]
    h = host.cmd({"cmd": "propose"})
    print(f"    the host proposed to Juniper: {h}")
    expect(h["wedding"] is not None, "the host is engaged to Juniper")
    time.sleep(3)
    g = guest.cmd({"cmd": "propose"})
    print(f"    the farmhand proposed to Juniper too: {g}")
    expect(g["wedding"] is not None,
           "today: the farmhand is engaged to Juniper as well (Stardew would refuse)")
