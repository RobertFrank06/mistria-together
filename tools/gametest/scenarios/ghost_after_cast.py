"""After a fishing cast the other player's copy stands and walks as before: its
animations loop again."""
from gametest import expect, until

NAME = "ghost_after_cast"
TAGS = ("sync",)
PLAYERS = 2
SETUP = "farm"


def run(session):
    session.connect()
    host = session.host
    until(lambda: host.cmd({"cmd": "ghost_cast"})["found"], "the host to draw the farmhand", 20)
    r = host.cmd({"cmd": "ghost_cast"})
    expect(r["cast_holds"], "the cast waits on its last frame")
    expect(r["idle_loops"], "and standing loops again after it")
    expect(r["shadow"], "it has its shadow")
