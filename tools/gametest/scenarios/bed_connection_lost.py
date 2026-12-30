"""The connection drops while a player waits in bed: it gets up and can play on."""
from gametest import settle, until
from gametest.scenarios._night import go_home

NAME = "bed_connection_lost"
TAGS = ("night",)
PLAYERS = 2
SETUP = "farm"
L = {"cmd": "lying"}


def run(session):
    session.connect()
    go_home(session.all)
    for g in reversed(session.all):
        settle(g)
        g.cmd({"cmd": "bed", "action": "sleep"})
        until(lambda: g.cmd(L)["lying"], f"{g.name} lies in bed", 5)
        g.cmd({"cmd": "session_off"})
        g.wait(lambda s: not s.get("online"), f"{g.name} offline", 20)
        until(lambda: not g.cmd(L)["lying"] and not g.cmd(L)["asleep"], f"{g.name} to stand up", 5)
        settle(g)
        if g is not session.host:
            g.cmd({"cmd": "session_join", "addr": "127.0.0.1"})
            g.wait(lambda s: s.get("online"), "the farmhand back", 40)
            settle(g, 60)
