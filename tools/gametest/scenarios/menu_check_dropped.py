"""The Multiplayer button checks the helper for half a second before opening.
Leaving the world in that time drops the check; the button must still work
afterwards."""
import os
import signal
import time

from gametest import until

NAME = "menu_check_dropped"
TAGS = ("menu",)
PLAYERS = 1


def run(session):
    game = session.host

    def page():
        return game.cmd({"cmd": "ui_page"})["id"]

    # Without a helper the panel always has to check first.
    os.killpg(game.companion.pid, signal.SIGKILL)
    game.companion.wait(timeout=10)
    game.wait(lambda s: not s.get("link_alive"), "the companion to be gone", 30)
    # Press the button and leave for the title at once.
    game.cmd({"cmd": "ui_open", "page": "panel"})
    game.cmd({"cmd": "quit_to_title"})
    game.wait(lambda s: s.get("title"), "the title screen", 60)
    game.restart_companion()
    time.sleep(5)  # longer than the longest check
    game.cmd({"cmd": "ui_open", "page": "panel"})
    until(lambda: page() == "mp_join", "the Multiplayer screen opens", 10)
