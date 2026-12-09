"""Y1: a guest's Build request that the host cannot carry out (here: no site at the
place asked for) is answered, so the guest is not left waiting after "Asked the
host to build it"."""
from gametest import expect, until

NAME = "building_guest_build_refused"
TAGS = ("progress",)
PLAYERS = 2
SETUP = "farm"


def run(session):
    host, guest = session.host, session.guests[0]
    session.connect()
    before = host.cmd({"cmd": "site_state"})
    guest.cmd({"cmd": "build_ask", "x": 1, "y": 1})
    until(lambda: guest.cmd({"cmd": "build_status"})["refused"] == 1,
          "the host answered the guest's request with a refusal", 15)
    st = guest.cmd({"cmd": "build_status"})
    expect(st["reason"] == "no site", f"the refusal names the reason ({st})")
    after = host.cmd({"cmd": "site_state"})
    expect(after["coops"] == before["coops"], f"nothing was built ({after})")
