"""V14: a tick step that throws every frame must not stop the others.

Case 1: the world clock step throws on the host. A guest still joins and
gets the world, which is sent by a later step of the same tick (sync).
Case 2: the ghost step throws on a guest. Its own pose still reaches the host.
"""
import time

from gametest import expect, until

NAME = "tick_isolation"
THROWS = True
TAGS = ("sync",)
PLAYERS = 2
MODES = ["new", "title"]


def run(session):
    host, guest = session.host, session.guests[0]
    host.cmd({"cmd": "session_host"})
    host.wait(lambda s: s.get("online"), "host online", 40)

    host.cmd({"cmd": "tick_throws", "part": "clock"})
    guest.cmd({"cmd": "title_join", "addr": "127.0.0.1", "name": "Mia"})
    guest.wait(lambda s: s.get("in_world") and s.get("online"), "guest in the world", 90)
    until(lambda: (guest.state().get("sync") or {}).get("adopted"), "the guest got the world", 60, step=1)
    until(lambda: (host.state().get("tick_errors") or {}).get("clock", 0) > 0, "the clock step to throw on the host", 15, step=1)
    expect((host.state().get("tick_errors") or {}).get("clock", 0) > 0, "the clock step did throw on the host")
    host.cmd({"cmd": "tick_throws", "part": ""})

    guest.cmd({"cmd": "tick_throws", "part": "ghost"})
    time.sleep(2)
    before = host.state()["peers"][0]["ghost"]["x"]
    guest.cmd({"cmd": "move", "dx": 1.0, "dy": 0.0, "frames": 120})
    until(lambda: abs(host.state()["peers"][0]["ghost"]["x"] - before) > 20,
          "the host sees the guest move although its ghost step throws", 20, step=1)
    until(lambda: (guest.state().get("tick_errors") or {}).get("ghost", 0) > 0, "the ghost step to throw on the guest", 15, step=1)
    expect((guest.state().get("tick_errors") or {}).get("ghost", 0) > 0, "the ghost step did throw on the guest")
    guest.cmd({"cmd": "tick_throws", "part": ""})
