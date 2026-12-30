"""A farmhand that leaves during the day keeps what it has (review saves S1):
the host's world already lacks the item it took and the ledger the gold it
spent, so the day must be in its save. Both ways out: Leave in the panel, and
the game's own return to the main menu."""
import time

from gametest import expect, expect_equal, join_farmhand, until

NAME = "farmhand_leave_keeps_bag"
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

    guest.cmd({"cmd": "give", "item": ITEM, "count": 3})
    guest.cmd({"cmd": "ui_open", "page": "panel"})
    until(lambda: guest.cmd({"cmd": "ui_page"})["id"] == "panel", "the panel", 10)
    guest.cmd({"cmd": "ui_tap", "label": "Leave"})
    until(lambda: guest.cmd({"cmd": "ui_page"})["id"] == "disconnect_confirm", "the question", 10)
    guest.cmd({"cmd": "ui_tap", "label": "Leave"})
    guest.wait(lambda s: s.get("title"), "back at the title", 60)
    join_farmhand(session, guest, "")
    expect_equal(count(guest), had + 3, "the items are there after Leave")
    time.sleep(2)
    expect(not guest.cmd({"cmd": "ui_page"})["popup"], "no popup about the farm it left itself")

    # At once after getting something, three times: the bag goes to the host only four times
    # a second, and the older one there replaced the farmhand's own.
    for i in range(1, 4):
        until(lambda: guest.cmd({"cmd": "bag_state"})["ok"], "its bag from the host", 10)
        guest.cmd({"cmd": "give", "item": ITEM, "count": 2})
        guest.cmd({"cmd": "quit_to_title"})
        guest.wait(lambda s: s.get("title"), "back at the title", 60)
        join_farmhand(session, guest, "")
        expect_equal(count(guest), had + 3 + 2 * i, "and after the game's own way out")
    expect_equal(guest.state()["tick_errors"], {}, "no errors")
