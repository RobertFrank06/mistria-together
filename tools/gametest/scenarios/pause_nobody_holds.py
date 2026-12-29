"""A game that stands paused with no menu open (one failed while it opened) goes on by
itself after a second; one that really has a menu open stays as it is."""
import time

from gametest import expect

NAME = "pause_nobody_holds"
TAGS = ("menu", "clock")
PLAYERS = 2
FPS = 60     # it looks before the pause is let go, which is counted in frames
SETUP = "farm"


def run(session):
    session.connect()
    for g in session.all:
        g.cmd({"cmd": "menu_open", "stuck": True})
        time.sleep(0.4)
        expect(g.state()["paused"], f"{g.name} stands paused")
        g.wait(lambda s: not s["paused"], "the pause to be let go", 10)
        g.cmd({"cmd": "ui_open", "page": "journal"})
        g.wait(lambda s: s["paused"], "the journal to pause this game", 10)
        time.sleep(3)
        expect(g.state()["paused"], f"{g.name}'s journal still holds it")
        g.cmd({"cmd": "ui_escape"})
        g.wait(lambda s: not s["paused"], "the journal closed", 10)
        expect(not g.state()["tick_errors"], f"no errors on {g.name}")
