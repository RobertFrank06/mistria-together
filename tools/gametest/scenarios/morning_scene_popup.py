"""A scene that starts when a farmhand wakes (their wedding) must
not be covered by the mod's "Waiting for the host's morning" popup (TODO
1g: the popup opens late, closes for a scene and stays closed after one)."""
import time

from gametest import expect
from gametest.scenarios._night import cal, go_home

NAME = "morning_scene_popup"
TAGS = ("night", "scene")
PLAYERS = 2
SETUP = "farm"


def run(session):
    session.connect()
    host, guest = session.host, session.guests[0]
    guest.cmd({"cmd": "wedding_tomorrow"})
    go_home(session.all)
    c0 = cal(host)
    for g in session.all:
        g.cmd({"cmd": "bed", "action": "sleep"})
    deadline = time.time() + 180
    covered = 0
    in_scene = 0
    while time.time() < deadline and in_scene < 20:
        for g in session.all:
            g.cmd({"cmd": "summary_next"})
        n = guest.cmd({"cmd": "night_state"})
        if cal(guest) > c0 and guest.cmd({"cmd": "children"})["scene"]:
            in_scene += 1
            # Popup and scene read in the same state: the popup may open
            # just before the scene starts and close as it does.
            if n.get("eod_scene") and "Waiting for the host" in (n.get("eod_popup_text") or ""):
                covered += 1
        time.sleep(1)
    print(f"    seconds in the wedding scene: {in_scene}, with the morning popup over it: {covered}")
    expect(in_scene > 0, "the farmhand's wedding started")
    expect(covered == 0, "the morning popup does not cover the wedding")
