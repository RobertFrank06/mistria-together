"""Ten games on one farm: everybody sees everybody, one
dropped item has one taker, objects placed by one are there for all, the frame
rate holds, and the night takes all of them to the same day. Needs about 30 GB
of free memory, so it only runs by name."""
import time

from gametest import FARM_X, FARM_Y, expect, expect_equal, expect_same_world, until
from gametest.scenarios._night import cal, finish_night, go_home
from gametest.scenarios._ground import near

NAME = "spike_ten_players"
TAGS = ("spike",)
PLAYERS = 10
FPS = 60     # faster, the day ends before the tenth has joined
SETUP = "farm"


def run(session):
    t0 = time.time()
    session.connect(timeout=120)
    host = session.host
    print(f"    all joined after {time.time() - t0:.0f} s; host snapshot worst frame {host.state()['sync'].get('snap_worst_us')} us")
    for i, g in enumerate(session.all):
        g.cmd({"cmd": "pos", "x": FARM_X + 12 * (i - 5), "y": FARM_Y})
    for g in session.all:
        g.wait(lambda s: len(s.get("peers", [])) == 9, f"{g.name} knows the others", 30)
        g.wait(lambda s: all(p.get("loc") == s.get("loc") for p in s["peers"]), f"{g.name} sees them all on the farm", 30)
    # Everybody walks about; the frames of each game are counted over 10 s.
    time.sleep(3)
    t1, first = time.time(), [g.state()["frame"] for g in session.all]
    while time.time() - t1 < 10:
        for i, g in enumerate(session.all):
            g.cmd({"cmd": "pos", "x": FARM_X + 12 * (i - 5) + (time.time() * 40) % 60, "y": FARM_Y})
    span = time.time() - t1
    rates = [round((g.state()["frame"] - f) / span) for g, f in zip(session.all, first)]
    print(f"    frames per second: {rates}")
    expect(min(rates) >= 50, "all ten games keep (nearly) their 60 frames")

    host.cmd({"cmd": "drop"})
    until(lambda: all(len(near(g)) == 1 for g in session.all), "all to see the dropped item", 20)
    time.sleep(2)
    had = [g.cmd({"cmd": "inv_total"}) for g in session.all]
    item = near(host)[0]
    for g in session.all:
        g.cmd({"cmd": "pos", "x": item["x"], "y": item["y"]})
    until(lambda: not any(near(g) for g in session.all), "the item to be taken", 20)
    time.sleep(1)
    now = [g.cmd({"cmd": "inv_total"}) for g in session.all]
    expect_equal(sum(a != b for a, b in zip(had, now)), 1, "exactly one of the ten got it")
    for g in session.all:
        g.cmd({"cmd": "popup_close"})
    expect_same_world(session.all, "grid", timeout=20)

    go_home(session.all)
    c0 = cal(host)
    for g in session.all:
        g.cmd({"cmd": "bed", "action": "sleep"})
    finish_night(session.all, c0, timeout=240)
    expect_equal(len({cal(g) for g in session.all}), 1, "all ten are in the same new day")
    expect(all(not g.state().get("tick_errors") for g in session.all), "no failed steps in any game")
