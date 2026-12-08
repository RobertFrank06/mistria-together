"""Spike: the Multiplayer button on the title screen. Manual only."""
import time

from gametest import RIG

NAME = "spike_title_button"
TAGS = ("spike",)
PLAYERS = 1
MODES = ["title"]
MANUAL = True


def run(session):
    g = session.host
    for _ in range(60):
        if g.cmd({"cmd": "title_button"})["exists"]:
            break
        time.sleep(1)
    time.sleep(2)
    info = g.cmd({"cmd": "title_button"})
    print("button", {k: v for k, v in info.items() if k != "rows"})
    for r in info["rows"]:
        print("row", r)
    print("after tap ", g.cmd({"cmd": "title_button", "tap": True}))
    time.sleep(2)
    print("popup now ", g.cmd({"cmd": "title_button"}))
    from gametest import screenshot, RIG
    screenshot(g, str(RIG / "screenshots" / "title.png"))
