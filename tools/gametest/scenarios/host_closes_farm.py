"""The host goes back to the title: the farmhand is told at once that the farm is closed,
with one way on, the main menu. If the host comes back first, the farmhand is back too."""
from gametest import expect, expect_equal, until

NAME = "host_closes_farm"
TAGS = ("farmhand", "menu")
PLAYERS = 2
SETUP = "farm"


def page(g):
    return g.cmd({"cmd": "ui_page"})


def run(session):
    session.connect()
    host, guest = session.host, session.guests[0]
    guest.cmd({"cmd": "save"})
    host.cmd({"cmd": "save"})
    for again in (True, False):
        host.cmd({"cmd": "quit_to_title"})
        host.wait(lambda s: s.get("title"), "the host at the title", 60)
        until(lambda: page(guest)["popup"] and page(guest)["id"] == "connection_lost", "the farmhand to be told", 10)
        expect_equal(page(guest)["labels"], ["Main menu"], "one way on")
        if again:
            host.cmd({"cmd": "title_load", "file": "autosave"})
            host.wait(lambda s: s.get("in_world"), "the farm loaded", 90)
            host.cmd({"cmd": "session_host"})
            guest.wait(lambda s: s.get("online") and (s.get("sync") or {}).get("adopted"), "back on the farm", 60)
            until(lambda: not page(guest)["popup"], "the popup to close by itself", 10)
    until(lambda: page(guest)["open"], "the popup to take input", 5)
    guest.cmd({"cmd": "ui_tap", "label": "Main menu"})
    guest.wait(lambda s: s.get("title"), "the farmhand at the main menu", 30)
    expect(True, "the farmhand is at the main menu")
