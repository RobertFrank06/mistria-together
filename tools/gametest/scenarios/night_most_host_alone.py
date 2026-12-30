"""Most are in bed and the night starts, but the host is still in a scene. Everyone else
leaves before it ends: the host's day ends all the same, and the farm is open again."""
import time

from gametest import expect, settle, until
from gametest.scenarios._night import cal, finish_night, go_home

NAME = "night_most_host_alone"
TAGS = ("night",)
PLAYERS = 3
HOSTING = {"bedtime": "most"}
N = {"cmd": "night_state"}


def run(session):
    session.connect()
    host, p2, p3 = session.all
    go_home(session.all)
    for g in session.all:
        settle(g)
    c0 = cal(host)
    host.cmd({"cmd": "scene_flag", "on": True})
    for g in (p2, p3):
        g.cmd({"cmd": "bed", "action": "sleep"})
    until(lambda: host.cmd(N)["gate_open"], "the night to start", 40)
    time.sleep(1)
    expect(not host.cmd(N)["eod"], "the host is still in its scene")
    for g in (p2, p3):
        g.cmd({"cmd": "session_off"})
    host.wait(lambda s: not s.get("peers"), "the others gone", 20)
    host.cmd({"cmd": "scene_flag", "on": False})
    until(lambda: host.cmd(N)["eod"], "the host's day to end", 20)
    finish_night([host], c0)
    settle(host, 60)
    expect(not host.cmd(N)["gate_open"], "a new day, and no night is waiting any more")
