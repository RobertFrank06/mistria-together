"""Spike for a playtest bridge: can a test drive the game through its own
input code and see the screen? Holds Right (the player walks), presses the
journal key (a game menu opens), and has the game save its own screenshot."""
import time

from gametest import RIG, expect, game_screenshot

NAME = "spike_playtest"
TAGS = ("spike",)
MANUAL = True
PLAYERS = 1
MODES = ["new"]
OUT = RIG / "screenshots"


def run(session):
    g = session.host
    OUT.mkdir(parents=True, exist_ok=True)
    time.sleep(3)
    before = g.state()
    print(f"    shot: {game_screenshot(g, OUT / 'playtest_0_start.png')}")
    g.cmd({"cmd": "key", "key": "Right", "frames": 60})
    time.sleep(2)
    after = g.state()
    print(f"    x {before.get('x')} -> {after.get('x')}")
    expect((after.get("x") or 0) > (before.get("x") or 0) + 20, "holding Right walks the player right")
    shot = game_screenshot(g, OUT / "playtest_1_walked.png")
    expect(shot is not None, f"a screenshot of this game ({shot})")
    g.cmd({"cmd": "key", "key": "Journal", "frames": 2})
    time.sleep(2)
    game_screenshot(g, OUT / "playtest_2_journal.png")
    st = g.state()
    print(f"    paused after journal key: {st.get('paused')} menu: {st.get('menu')}")
