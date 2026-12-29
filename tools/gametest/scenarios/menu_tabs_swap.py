"""Going from one page to another (Join to Host and back) swaps the window at once:
with the old one fading out and the new one fading in, it looked as if something
closed and opened, and the dark behind it flashed (2026-12-29)."""
import time

from gametest import expect, until

NAME = "menu_tabs_swap"
TAGS = ("menu",)
PLAYERS = 1
MODES = ["title"]
FPS = 60


def run(session):
    game = session.host

    def page():
        return game.cmd({"cmd": "ui_page"})

    def frames():
        return game.cmd({"cmd": "ui_frames"})["frames"]

    game.cmd({"cmd": "ui_open", "page": "join"})
    until(lambda: page()["id"] == "mp_join", "the Multiplayer window", 15)
    time.sleep(1)
    for turn in range(3):
        for tab, there in (("Host", "mp_host"), ("Join", "mp_join")):
            game.cmd({"cmd": "ui_tap", "label": tab, "watch": True})
            until(lambda: page()["id"] == there, f"the {tab} tab", 5)
            until(lambda: len(frames()) >= 30, "half a second of frames", 5)
            odd = [f for f in frames() if abs(f[0] - 1) > 0.02 or abs(f[1] - 1) > 0.02]
            expect(not odd, f"{tab}: one whole window in every frame (not so: {odd[:4]})")
    game.cmd({"cmd": "ui_tap", "label": "Host"})
    game.cmd({"cmd": "ui_tap", "label": "Back"})
    until(lambda: not page()["popup"], "no window left behind", 5)
