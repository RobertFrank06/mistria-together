"""Hosting, joining, pausing, a night and leaving put no messages on the left of the
screen: what matters is seen in the game itself (DESIGN.md section 10). What a friend
says still comes."""
import time

from gametest import expect, expect_equal, until
from gametest.scenarios._night import cal, finish_night, go_home

NAME = "quiet_screen"
TAGS = ("menu",)
PLAYERS = 2
SETUP = "farm"
FRESH = True


def told(g):
    return [l.split("toast: ", 1)[1].strip() for l in g.log().splitlines() if "toast: " in l]


def run(session):
    session.connect()
    host, guest = session.host, session.guests[0]
    def labels(g):
        p = g.cmd({"cmd": "ui_page"})
        return p["labels"] if p["id"] == "panel" and p["open"] else []

    host.cmd({"cmd": "ui_open", "page": "panel"})
    for button, then in (("Pause game", "Resume game"), ("Resume game", "Pause game")):
        until(lambda: button in labels(host), "the panel", 10)
        host.cmd({"cmd": "ui_tap", "label": button})
        until(lambda: then in labels(host), f"the panel with {then}", 10)
        time.sleep(1)
    host.cmd({"cmd": "ui_tap", "label": "Close"})
    go_home(session.all)
    c0 = cal(host)
    host.cmd({"cmd": "bed", "action": "sleep"})
    time.sleep(1)
    guest.cmd({"cmd": "bed", "action": "sleep"})
    finish_night(session.all, c0)
    guest.cmd({"cmd": "ui_open", "page": "panel"})
    until(lambda: guest.cmd({"cmd": "ui_page"})["id"] == "panel", "the panel opens", 10)
    guest.cmd({"cmd": "ui_tap", "label": "Say something"})
    guest.cmd({"cmd": "ui_type", "text": "hello you"})
    until(lambda: any("hello you" in t for t in told(host)), "the friend's words", 20)
    expect_equal([t for t in told(host) if "hello you" not in t], [], "nothing else on the host's screen")
    guest.cmd({"cmd": "quit_to_title"})
    host.wait(lambda s: not s.get("peers"), "alone again", 30)
    time.sleep(2)
    for g in session.all:
        expect(not [t for t in told(g) if "hello you" not in t], f"{g.name} saw no message: {told(g)}")
