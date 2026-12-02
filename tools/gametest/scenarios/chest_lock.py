"""A chest is open for one player at a time."""
import time

from gametest import expect, until

NAME = "chest_lock"
TAGS = ("items",)
PLAYERS = 2
SETUP = "farm"


def run(session):
    session.connect()
    host, guest = session.host, session.guests[0]
    info = host.cmd({"cmd": "bin_info"})
    x, y = info["x"], info["y"]
    guest.cmd({"cmd": "chest_open", "x": x, "y": y})
    until(lambda: guest.cmd({"cmd": "chest_state"})["menu"], "the guest's chest menu to open")
    expect(guest.cmd({"cmd": "chest_state"})["menu"], "the guest has the chest open")
    host.cmd({"cmd": "chest_open", "x": x, "y": y})
    time.sleep(2)
    expect(not host.cmd({"cmd": "chest_state"})["menu"], "the host is refused while it is in use")
    guest.cmd({"cmd": "chest_close"})
    until(lambda: not guest.cmd({"cmd": "chest_state"})["menu"], "the guest's chest menu to close")
    time.sleep(2)   # the host learns that the lock is free
    host.cmd({"cmd": "chest_open", "x": x, "y": y})
    until(lambda: host.cmd({"cmd": "chest_state"})["menu"], "the host's chest menu to open")
    expect(host.cmd({"cmd": "chest_state"})["menu"], "the host can open it once the guest is done")
