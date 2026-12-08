"""X39: with three players, a guest whose connection drops while all three wait
at their summary is not left at its summary when the others move on."""
import time

from gametest import expect
from gametest.scenarios._night import cal, finish_night, go_home

NAME = "night_drop_three_players"
TAGS = ("night",)
PLAYERS = 3
SETUP = "farm"


def run(session):
    session.connect()
    host, g1, g2 = session.all
    time.sleep(5)
    go_home(session.all)
    c0 = cal(host)
    for g in session.all:
        g.cmd({"cmd": "bed", "action": "sleep"})
    host.wait(lambda s: (s.get("night") or {}).get("gate_open"), "the night is announced", 60)
    for g in session.all:
        g.wait(lambda s: (s.get("night") or {}).get("eod_button"), f"{g.name}'s summary", 60)
    g1.cmd({"cmd": "session_off"})
    host.wait(lambda s: len(s.get("peers", [])) == 1, "guest 1 gone", 20)
    g1.cmd({"cmd": "session_join", "addr": "127.0.0.1"})
    host.wait(lambda s: len(s.get("peers", [])) == 2, "guest 1 is back", 40)
    time.sleep(6)
    finish_night(session.all, c0, timeout=120)
    expect(all(cal(g) != c0 for g in session.all), "all three players are in the next day")
