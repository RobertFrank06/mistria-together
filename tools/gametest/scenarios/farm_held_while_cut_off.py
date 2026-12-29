"""A farmhand whose connection dropped cannot take things from the farm (the
next snapshot would bring them back: two of each) or put things there (they
would be lost). A bed still works, and everything does once it is back."""
from gametest import expect, until

NAME = "farm_held_while_cut_off"
TAGS = ("items", "farmhand")
PLAYERS = 2
SETUP = "farm"


def menu(g):
    return g.cmd({"cmd": "chest_state"})["menu"]


def run(session):
    session.connect()
    host, guest = session.host, session.guests[0]
    info = host.cmd({"cmd": "bin_info"})
    x, y = info["x"], info["y"]
    guest.cmd({"cmd": "session_off"})
    host.wait(lambda s: len(s.get("peers", [])) == 0, "guest gone", 20)
    expect(guest.cmd({"cmd": "interact", "x": x, "y": y})["vetoed"], "the shipping bin is out of reach while cut off")
    expect(guest.cmd({"cmd": "tool_targets", "x": x, "y": y})["count"] == 0, "a tool hits nothing while cut off")
    guest.cmd({"cmd": "session_join", "addr": "127.0.0.1"})
    guest.wait(lambda s: (s.get("sync") or {}).get("adopted"), "back on the farm", 60)
    until(lambda: guest.cmd({"cmd": "tool_targets", "x": x, "y": y})["count"] == 1, "tools to work again", 10)
    guest.cmd({"cmd": "chest_open", "x": x, "y": y})
    until(lambda: menu(guest), "the bin to open for the farmhand again", 10)
    expect(menu(guest), "the bin opens again")
