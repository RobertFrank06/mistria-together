"""World unlocks whose requirement also has an `or` or `invert` part reach a
farmhand too: the broken bell and the priestess's crystal (story review S4)."""
from gametest import expect_equal, until

NAME = "progress_unlock_bell"
TAGS = ("progress",)
PLAYERS = 2
SETUP = "farm"


def run(session):
    session.connect()
    host, guest = session.host, session.guests[0]

    def mods(g):
        return [m["i"] for m in g.cmd({"cmd": "wm_probe"})["mods"] if m["on"]]

    before = mods(host)
    for scene in ("repair_the_bell_tower_pt_1", "dragon_tablet_pt_4"):
        host.cmd({"cmd": "scene_mark", "id": scene})
    until(lambda: len(mods(host)) > len(before), "the host's unlocks", 10)
    want = mods(host)
    try:
        until(lambda: mods(guest) == want, "the farmhand to have them", 15)
    except AssertionError:
        pass
    print(f"    new on the host: {sorted(set(want) - set(before))}")
    expect_equal(mods(guest), want, "the farmhand has every unlock of the host")
