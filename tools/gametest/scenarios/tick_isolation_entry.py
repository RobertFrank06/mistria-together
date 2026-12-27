"""V14: the step that runs when a world is entered throws on a guest; the
guest still joins, gets the world and its tick goes on. Without the guard the
guest only loses one frame, so what this pins is that the step is guarded: the
log line comes from the guard."""
from gametest import expect, until

NAME = "tick_isolation_entry"
THROWS = True
TAGS = ("sync",)
PLAYERS = 2
MODES = ["new", "title"]


def run(session):
    host, guest = session.host, session.guests[0]
    host.cmd({"cmd": "session_host"})
    host.wait(lambda s: s.get("online"), "host online", 40)
    guest.cmd({"cmd": "tick_throws", "part": "world_entered"})
    guest.cmd({"cmd": "title_join", "addr": "127.0.0.1", "name": "Mia"})
    guest.wait(lambda s: s.get("in_world") and s.get("online"), "guest in the world", 90)
    until(lambda: (guest.state().get("sync") or {}).get("adopted"), "the guest got the world", 60, step=1)
    until(lambda: (guest.state().get("tick_errors") or {}).get("world_entered", 0) > 0, "the world-entered step to throw", 15, step=1)
    expect((guest.state().get("tick_errors") or {}).get("world_entered", 0) > 0, "the world-entered step did throw")
