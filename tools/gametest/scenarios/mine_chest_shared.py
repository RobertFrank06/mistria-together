"""A treasure chest on a shared mine floor: the host opens it. Opening only
sets the chest's `is_open` (Breakables.gml) and drops ore there, so unless
the mod sends it, the farmhand can open the same chest again and loot it a
second time. Stardew: one chest, one opener."""
import time

from gametest import expect, until
from gametest.scenarios._mines import enter

NAME = "mine_chest_shared"
TAGS = ("mines",)
PLAYERS = 2
SETUP = "farm"


def chest(g, x, y, **kw):
    return g.cmd({"cmd": "mine_chest", "x": x, "y": y, **kw})


def run(session):
    session.connect()
    enter(session, [1, 1])
    host, guest = session.host, session.guests[0]
    s = host.state()
    x, y = int(s["x"]) // 8 + 6, int(s["y"]) // 8
    put = chest(host, x, y, put=True)
    expect(put["object"] != "", f"the host put a chest ({put})")
    x, y = put["x"], put["y"]
    until(lambda: chest(guest, x, y)["object"] != "", "the farmhand to have the chest", 15)
    chest(host, x, y, open=True)
    until(lambda: chest(host, x, y)["open"], "the host's chest to open", 10)
    time.sleep(5)
    g = chest(guest, x, y)
    print(f"    the farmhand's chest: {g}")
    expect(g["open"], "the chest is open for the farmhand too")
    expect(g["drawn_open"], "and it is drawn open")
