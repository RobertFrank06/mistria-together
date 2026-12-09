"""Animal Festival day (Winter 10): both players entered the host's hen; the
judging scene (`the_animal_festival`, played on turning in the quest to
Josephine) runs in each game, ranks the entry from that game's animal data,
and ends without moving the day; both stay in step."""
import time

from gametest import expect, expect_equal, settle, teleport
from gametest.scenarios._night import cal, finish_night, go_home

NAME = "animal_festival_scene"
TAGS = ("animals", "scene")
PLAYERS = 2
SETUP = "farm"
Q = {"cmd": "quest", "id": "the_animal_festival"}


def run(session):
    session.connect()
    host, guest = session.host, session.guests[0]
    host.cmd({"cmd": "animal_add"})
    host.cmd({"cmd": "animal_hearts", "points": 700})
    go_home(session.all)
    c0 = cal(host)
    for g in session.all:
        g.cmd({"cmd": "bed", "action": "sleep"})
    finish_night(session.all, c0)
    for g in session.all:
        settle(g, 60)
    for g in session.all:
        g.cmd({"cmd": "calendar", "day": 93})   # Winter 10
        g.cmd({"cmd": "quest_start", "id": "the_animal_festival"})
    entries = [g.cmd({"cmd": "festival_enter"}) for g in session.all]
    expect_equal(entries[1]["reward"], entries[0]["reward"], "both entries score the same")
    teleport(session.all, "town", 1000, 1300, timeout=40)
    c1 = cal(host)
    for g in session.all:
        g.cmd({"cmd": "scene_play", "id": "the_animal_festival"})
    time.sleep(2)
    deadline = time.time() + 240
    while time.time() < deadline:
        if all(g.cmd({"cmd": "scene_seen", "id": "the_animal_festival"})["seen"] and not g.cmd(Q)["scene"] for g in session.all):
            break
        for g in session.all:
            if g.cmd(Q)["scene"] and not g.cmd({"cmd": "textbox_next"})["open"]:
                g.cmd({"cmd": "popup_close"})
        time.sleep(0.7)
    for g in session.all:
        s = g.cmd({"cmd": "scene_seen", "id": "the_animal_festival"})
        print(f"    {g.name}: seen {s['seen']}, quest {g.cmd(Q)}, in world {g.state().get('in_world')}")
        expect(s["seen"] and not g.cmd(Q)["scene"], f"{g.name}: the judging played to its end")
    expect(cal(host) == cal(guest) == c1, "the festival did not move anybody's day")
