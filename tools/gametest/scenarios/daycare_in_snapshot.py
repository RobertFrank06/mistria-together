"""X43: the host's daycare reaches a joining guest in the world snapshot."""
from gametest import expect

NAME = "daycare_in_snapshot"
TAGS = ("progress",)
PLAYERS = 2
SETUP = "farm"


def run(session):
    host, guest = session.host, session.guests[0]
    host.cmd({"cmd": "animal_add"})
    sent = host.cmd({"cmd": "daycare_send"})
    expect(sent["daycare"] == 1 and sent["coops"] == 0, f"the host's animal is in daycare, not the coop ({sent})")
    session.connect()
    g = guest.cmd({"cmd": "daycare_count"})
    h = host.cmd({"cmd": "daycare_count"})
    expect(h["daycare"] == 1 and h["coops"] == 0, f"the host still has 1 in daycare, 0 in the coop ({h})")
    expect(g["daycare"] == 1, f"the guest shows 1 in daycare (without the fix: 0) ({g})")
    expect(g["coops"] == 0, f"the guest shows 0 in the coop ({g})")
