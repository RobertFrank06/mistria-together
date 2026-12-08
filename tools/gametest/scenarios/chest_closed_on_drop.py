"""X27: a chest open on a guest whose session drops is closed with the session."""
from gametest import expect, until

NAME = "chest_closed_on_drop"
TAGS = ("items",)
PLAYERS = 2
SETUP = "farm"


def run(session):
    session.connect()
    host, guest = session.host, session.guests[0]
    info = host.cmd({"cmd": "bin_info"})
    guest.cmd({"cmd": "chest_open", "x": info["x"], "y": info["y"]})
    until(lambda: guest.cmd({"cmd": "chest_state"})["menu"], "the guest's chest menu to open")
    guest.cmd({"cmd": "session_off"})
    until(lambda: not guest.cmd({"cmd": "chest_state"})["menu"], "the chest menu to close with the session", 10)
    expect(not guest.cmd({"cmd": "chest_state"})["menu"], "the guest has no chest open")
