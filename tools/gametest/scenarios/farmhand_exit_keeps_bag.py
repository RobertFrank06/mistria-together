"""A farmhand that closes the whole game keeps its day: "Exit to desktop" ends the
game at once, so it is saved when that page of the Settings opens (saves review
S1). A crash still goes back to the morning."""
import time

from gametest import expect_equal, join_farmhand

NAME = "farmhand_exit_keeps_bag"
TAGS = ("farmhand", "items")
PLAYERS = 2
MODES = ["new", "title"]
ITEM = "turnip"


def count(g):
    return g.cmd({"cmd": "bag_count", "item": ITEM})["n"]


def run(session):
    host, guest = session.host, session.guests[0]
    host.cmd({"cmd": "session_host"})
    host.wait(lambda s: s.get("online"), "host online", 40)
    join_farmhand(session, guest, "Mia")
    had = count(guest)
    guest.cmd({"cmd": "give", "item": ITEM, "count": 2})
    guest.cmd({"cmd": "settings_exit"})
    time.sleep(1)
    guest.cmd({"cmd": "exit_unsaved"})
    guest.wait(lambda s: s.get("title"), "back at the title", 60)
    join_farmhand(session, guest, "")
    expect_equal(count(guest), had + 2, "what it had when the exit page opened")
