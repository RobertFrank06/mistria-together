"""A chest the host opened while it was hosting alone stays the host's when a
guest then joins: the guest is refused while the host's menu is open and gets
it once the host has closed it."""
import time

from gametest import (FARM_ROOM, FARM_X, FARM_Y, expect, join_farmhand, until, wait_arrived)

NAME = "chest_open_before_join"
TAGS = ("items",)
PLAYERS = 2
SETUP = "farm"


def menu(game):
    return game.cmd({"cmd": "chest_state"})["menu"]


def run(session):
    host, guest = session.host, session.guests[0]
    host.cmd({"cmd": "session_host"})
    host.wait(lambda s: s.get("online"), "host online", 40)
    info = host.cmd({"cmd": "bin_info"})
    x, y = info["x"], info["y"]
    host.cmd({"cmd": "chest_open", "x": x, "y": y})
    until(lambda: menu(host), "the host's chest menu to open")
    join_farmhand(session, guest, "Mia")
    guest.cmd({"cmd": "tp", "room": FARM_ROOM, "x": FARM_X, "y": FARM_Y}, timeout=45)
    wait_arrived(guest, 30)
    host.wait(lambda s: len(s.get("peers", [])) == 1, "the host sees the guest", 20)
    expect(menu(host), "the host still has the chest open after the guest joined")
    guest.cmd({"cmd": "chest_open", "x": x, "y": y})
    time.sleep(2)   # nothing must happen: the host's answer is a refusal
    expect(not menu(guest), "the guest is refused while the host has the chest open")
    host.cmd({"cmd": "chest_close"})
    until(lambda: not menu(host), "the host's chest menu to close")
    time.sleep(1)   # the lock, if the host took one late, is released
    guest.cmd({"cmd": "chest_open", "x": x, "y": y})
    until(lambda: menu(guest), "the guest's chest menu to open")
    expect(menu(guest), "the guest can open it once the host is done")
    guest.cmd({"cmd": "chest_close"})
    until(lambda: not menu(guest), "the guest's chest menu to close")
    # The host has it open while its only guest leaves and comes back.
    time.sleep(1)
    host.cmd({"cmd": "chest_open", "x": x, "y": y})
    until(lambda: menu(host), "the host's chest menu to open again")
    guest.cmd({"cmd": "quit_to_title"})
    guest.wait(lambda s: s.get("title"), "the guest at the title", 60)
    host.wait(lambda s: len(s.get("peers", [])) == 0, "the guest is gone", 20)
    host.cmd({"cmd": "chest_close"})
    until(lambda: not menu(host), "the host's chest menu to close alone")
    host.cmd({"cmd": "chest_open", "x": x, "y": y})
    until(lambda: menu(host), "the host's chest menu to open alone")
    join_farmhand(session, guest, "")
    host.wait(lambda s: len(s.get("peers", [])) == 1, "the guest is back", 40)
    guest.cmd({"cmd": "tp", "room": FARM_ROOM, "x": FARM_X, "y": FARM_Y}, timeout=45)
    wait_arrived(guest, 30)
    guest.cmd({"cmd": "chest_open", "x": x, "y": y})
    time.sleep(2)
    expect(not menu(guest), "the guest is refused again after it came back")
