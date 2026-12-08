"""X46: a guest cannot adopt animals (it would pay for nothing); the host can."""
import time

from gametest import expect, until

NAME = "animal_menu_guest"
TAGS = ("progress",)
PLAYERS = 2
SETUP = "farm"


def run(session):
    session.connect()
    host, guest = session.host, session.guests[0]
    guest.cmd({"cmd": "menu_spawn", "name": "adoption"})
    until(lambda: not guest.cmd({"cmd": "menu_is_open"})["open"], "the adoption menu to close on the guest", 10)
    expect(not guest.cmd({"cmd": "menu_is_open"})["open"], "the guest has no adoption menu")
    host.cmd({"cmd": "menu_spawn", "name": "adoption"})
    time.sleep(2)
    expect(host.cmd({"cmd": "menu_is_open"})["open"], "the host keeps its adoption menu")
    # X43: the daycare is the host's as well.
    guest.cmd({"cmd": "menu_spawn", "name": "daycare"})
    until(lambda: not guest.cmd({"cmd": "menu_is_open", "name": "daycare"})["open"], "the daycare menu to close on the guest", 10)
    expect(not guest.cmd({"cmd": "menu_is_open", "name": "daycare"})["open"], "the guest has no daycare menu")
