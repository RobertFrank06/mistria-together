"""The host chose "most in bed": with two of three in bed the third is told, and the day
ends 20 seconds later, for the third too, whatever it has open. Getting up in between
stops it. It is an ordinary night for the third: it did not pass out."""
import time

from gametest import expect, expect_equal, settle, until
from gametest.scenarios._night import cal, finish_night, go_home

NAME = "night_most_in_bed"
TAGS = ("night",)
PLAYERS = 3
HOSTING = {"bedtime": "most"}
N = {"cmd": "night_state"}
SLEEP = {"cmd": "bed", "action": "sleep"}


def run(session):
    session.connect()
    host, p2, p3 = session.all
    go_home(session.all)
    for g in session.all:
        settle(g)
    c0 = cal(host)
    gold = p3.cmd({"cmd": "save_info"})["gold"]
    p2.cmd(SLEEP)
    time.sleep(1)
    expect(not host.cmd(N)["soon"], "one of three is not most")
    host.cmd(SLEEP)
    for g in session.all:
        until(lambda: g.cmd(N)["soon"], f"{g.name} to know that the day ends soon", 5)
    expect("ends in a moment" in p2.cmd(N)["popup_text"], "the waiting window says so")
    time.sleep(5)
    p2.cmd({"cmd": "bed", "action": "get_up"})
    until(lambda: not any(g.cmd(N)["soon"] for g in session.all), "it to be called off", 5)
    time.sleep(17)
    expect(cal(host) == c0 and not host.cmd(N)["gate_open"], "and the day goes on")
    # The third one has a menu open the whole time.
    p3.cmd({"cmd": "ui_open", "page": "journal"})
    t0 = time.time()
    p2.cmd(SLEEP)
    until(lambda: host.cmd(N)["gate_open"], "the night to start", 40)
    expect(15 < time.time() - t0 < 26, f"after about 20 seconds ({time.time() - t0:.0f})")
    until(lambda: p3.cmd(N)["eod"], "the day of the third to end with its menu closed", 20)
    finish_night(session.all, c0)
    for g in session.all:
        settle(g, 60)
    expect_equal([cal(g) for g in session.all], [cal(host)] * 3, "the same new day for all")
    expect_equal(p3.cmd({"cmd": "save_info"})["gold"], gold, "the third did not pay for passing out")
