"""A helper that was killed or crashed leaves its status file behind. The
Multiplayer button must then say that the helper is not running, not show a
screen on which nothing happens."""
import os
import signal
import time

from gametest import expect, until

NAME = "menu_helper_gone"
TAGS = ("menu",)
PLAYERS = 1
MODES = ["title"]


def page(g):
    return g.cmd({"cmd": "ui_page"})


def run(session):
    game = session.host
    link = game.ipc / "link.json"
    until(link.exists, "the companion publishes its status", 20)
    os.killpg(game.companion.pid, signal.SIGKILL)
    game.companion.wait(timeout=10)
    expect(link.exists(), "the killed companion left link.json behind")

    time.sleep(4)  # the title screen notices within seconds
    game.cmd({"cmd": "ui_open", "page": "panel"})
    time.sleep(3)  # nothing must happen: no Multiplayer screen
    p = page(game)
    expect(p["id"] != "mp_join", "no Multiplayer screen without a helper")
    expect(p["popup"], "the player is told the helper is not running")

    # With the helper back, the same button opens the screen again.
    game.restart_companion()
    time.sleep(2)  # let it replace the old status file
    game.cmd({"cmd": "ui_open", "page": "panel"})
    until(lambda: page(game)["id"] == "mp_join", "the Multiplayer screen opens", 10)
