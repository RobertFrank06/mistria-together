"""Animal Festival day (Winter 10): both players entered the host's hen; the
judging scene (`the_animal_festival`, played on turning in the quest to
Josephine, as here) runs in each game, ranks the entry from that game's animal data,
and ends without moving the day; both stay in step."""
import time

from gametest import expect, expect_equal, settle, teleport, until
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
    # Winter 9; the night brings the festival morning, set up as the game does.
    for g in session.all:
        g.cmd({"cmd": "calendar", "day": 92})
    time.sleep(1)
    go_home(session.all)
    c0 = cal(host)
    for g in session.all:
        g.cmd({"cmd": "bed", "action": "sleep"})
    finish_night(session.all, c0)
    for g in session.all:
        settle(g, 60)
    expect(cal(host) == 93 * 86400, f"Winter 10 ({cal(host)})")
    for g in session.all:
        g.cmd({"cmd": "quest_start", "id": "the_animal_festival"})
    entries = [g.cmd({"cmd": "festival_enter"}) for g in session.all]
    expect_equal(entries[1]["reward"], entries[0]["reward"], "both entries score the same")
    # 8:00: Josephine has walked to her podium (the clock jump moves the
    # townspeople as the game does), instead of waiting for her from 6:00.
    host.cmd({"cmd": "clock", "set": 8 * 3600})
    teleport(session.all, "town", 1000, 1300, timeout=40)
    c1 = cal(host)
    # Turned in to Josephine as a player does: talk to her first (she explains
    # the festival, which the turn-in needs), then turn in, which scores the
    # entries and writes the placings the judging scene reads (QuestLog).
    # She explains the festival only once she stands at her podium (she walks
    # there from 6:00), and talks once a day: wait for her, as a player would.
    for g in session.all:
        until(lambda: g.cmd({"cmd": "josephine", "met": True}).get("arrived"), f"{g.name}: Josephine at her podium", 240, step=1)
        expect(g.cmd({"cmd": "josephine", "do": "talk"})["done"], f"{g.name}: Josephine talks")
        until(lambda: not g.cmd({"cmd": "textbox_next"})["open"], f"{g.name}: her talk ends", 60, step=0.15)
        expect(g.cmd({"cmd": "josephine", "do": "turn_in"})["done"], f"{g.name}: Josephine takes the quest")
    time.sleep(1)
    for g in session.all:
        expect(g.cmd({"cmd": "popup_close", "index": 1})["closed"], f"{g.name}: the turn-in asked to start the judging")
    time.sleep(1)
    deadline = time.time() + 240
    while time.time() < deadline:
        if all(g.cmd({"cmd": "scene_seen", "id": "the_animal_festival"})["seen"] and not g.cmd(Q)["scene"] for g in session.all):
            break
        for g in session.all:
            # Her turn-in lines come first, then the scene starts.
            if not g.cmd({"cmd": "textbox_next"})["open"] and g.cmd(Q)["scene"]:
                g.cmd({"cmd": "popup_close"})
        time.sleep(0.15)
    for g in session.all:
        s = g.cmd({"cmd": "scene_seen", "id": "the_animal_festival"})
        print(f"    {g.name}: seen {s['seen']}, quest {g.cmd(Q)}, in world {g.state().get('in_world')}")
        expect(s["seen"] and not g.cmd(Q)["scene"], f"{g.name}: the judging played to its end")
    expect(cal(host) == cal(guest) == c1, "the festival did not move anybody's day")
