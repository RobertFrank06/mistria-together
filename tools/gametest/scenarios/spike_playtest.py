"""The playtest bridge (tools/playtest.py): can a test drive the game through
its own input code and see the screen? Holds Right (the player walks), holds
Down+Right together (both at once), moves the game's mouse to a room position
(the game's cursor lands there), presses the journal key (a game menu opens),
and takes screenshots of this one game."""
import time

from gametest import RIG, expect, game_screenshot

NAME = "spike_playtest"
TAGS = ("spike",)
MANUAL = True
PLAYERS = 1
MODES = ["new"]
OUT = RIG / "screenshots"


def run(session):
    import playtest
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

    g.cmd({"cmd": "key", "keys": ["Down", "Right"], "frames": 30})
    time.sleep(1.5)
    both = g.state()
    print(f"    Down+Right: {after.get('x')},{after.get('y')} -> {both.get('x')},{both.get('y')}")
    expect(both["x"] > after["x"] + 10 and both["y"] > after["y"] + 10, "two inputs held at once")

    # The mouse is a real pointer in the game's own X display.
    tx, ty = both["x"] + 40, both["y"] - 20
    xd = playtest.XDisplay(g)
    try:
        cam = both["cam"]
        sx = (tx - cam[0]) * xd.w / (cam[2] - cam[0])
        sy = (ty - cam[1]) * xd.h / (cam[3] - cam[1])
        xd.move(sx + 1, sy)
        time.sleep(0.05)
        xd.move(sx, sy)
    finally:
        xd.close()
    time.sleep(1)
    m = g.state()
    print(f"    mouse to {tx},{ty}: the game reads {m.get('mouse')}, using_mouse {m.get('using_mouse')}")
    expect(m.get("mouse") and abs(m["mouse"][0] - tx) <= 2 and abs(m["mouse"][1] - ty) <= 2,
           "the game's cursor is where the bridge put it")

    g.cmd({"cmd": "key", "key": "Journal", "frames": 2})
    time.sleep(2)
    game_screenshot(g, OUT / "playtest_2_journal.png")
    st = g.state()
    print(f"    paused after journal key: {st.get('paused')}")
    expect(st.get("paused"), "the journal key opens the journal (the game pauses)")
