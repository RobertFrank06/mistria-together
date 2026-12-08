"""X47: on a guest, Ryis' ledger offers the shop only; the host keeps every option."""
import time

from gametest import expect

NAME = "ryis_guest_locked"
TAGS = ("progress",)
PLAYERS = 2
SETUP = "farm"


def run(session):
    session.connect()
    host, guest = session.host, session.guests[0]
    for g in (host, guest):
        expect(g.cmd({"cmd": "ryis_make"})["made"], f"{g.name} has a ledger")
    time.sleep(3)
    h = host.cmd({"cmd": "ryis_open"})["unlocked"]
    g = guest.cmd({"cmd": "ryis_open"})["unlocked"]
    expect(len(g) >= 2 and g[0], f"the guest's shop button is open ({g})")
    expect(not any(g[1:]), f"the guest's other options are locked ({g})")
    expect(len(h) == len(g) and h[0], f"the host's menu has the same buttons ({h})")
