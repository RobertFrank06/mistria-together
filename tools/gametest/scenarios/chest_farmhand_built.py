"""The shipping box by the house, opened by a farmhand with the game's own key: the
window has to have its slots. It opens only when the host's answer is there; the
game's code then ran without the box as its `self` and stopped halfway, which left
an empty, dark screen (2026-12-29)."""
from gametest import expect, expect_equal, until

NAME = "chest_farmhand_built"
TAGS = ("items", "farmhand")
PLAYERS = 2
SETUP = "farm"


def state(g):
    return g.cmd({"cmd": "chest_state"})


def run(session):
    session.connect()
    host, guest = session.host, session.guests[0]
    box = host.cmd({"cmd": "bin_info"})
    for _ in range(3):
        for g in (guest, host):
            g.cmd({"cmd": "chest_open", "x": box["x"], "y": box["y"]})
            until(lambda: state(g)["menu"], f"{g.name}: the box with its slots", 8)
            expect(state(g)["held"] != "", f"{g.name} has the box")
            g.cmd({"cmd": "chest_close"})
            until(lambda: not state(g)["menu"] and state(host)["locks"] == [], f"{g.name}: the box free again", 8)
    expect_equal(guest.state()["tick_errors"], {}, "no errors")
