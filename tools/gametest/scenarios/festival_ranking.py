"""Spring and Harvest Festival days: each player talks to the judge in the
square and gets the placement scene for their own score (`quest_artifacts`).
The farmhand gathered more than the host: first place for the farmhand,
third for the host, each in their own game; the day goes on for both."""
import time

from gametest import expect, teleport
from gametest.scenarios._night import cal

NAME = "festival_ranking"
TAGS = ("progress", "scene")
PLAYERS = 2
SETUP = "farm"
FESTIVALS = (
    # announcement day, festival day, quest, score key, scene prefix
    (13, 16, "the_spring_festival", "spring_festival", "spring_festival"),
    (62, 65, "the_harvest_festival", "harvest_festival", "harvest_festival"),
)


def click_through(games, until, Q, timeout=150):
    deadline = time.time() + timeout
    while time.time() < deadline:
        if until():
            return True
        for g in games:
            if g.cmd(Q)["scene"] and not g.cmd({"cmd": "textbox_next"})["open"]:
                g.cmd({"cmd": "popup_close"})
        time.sleep(0.7)
    return until()


def run(session):
    session.connect()
    for f in FESTIVALS:
        festival(session, *f)


def festival(session, announce, day, quest, key, prefix):
    host, guest = session.host, session.guests[0]
    Q = {"cmd": "quest", "id": quest}
    for g in session.all:
        g.cmd({"cmd": "calendar", "day": announce})
        g.cmd({"cmd": "tp", "room": "player_home", "x": 200, "y": 200})
    time.sleep(6)
    for g in session.all:
        g.cmd({"cmd": "tp", "room": "farm", "x": 800, "y": 800})
    expect(click_through(session.all, lambda: all(g.cmd(Q)["active"] and not g.cmd(Q)["scene"] for g in session.all), Q),
           f"both have {quest}")
    host.cmd({"cmd": "festival_score", "key": key, "tier": 1})
    guest.cmd({"cmd": "festival_score", "key": key, "tier": 3})
    for g in session.all:
        g.cmd({"cmd": "calendar", "day": day})
    c0 = cal(host)
    teleport(session.all, "town", 1000, 1300, timeout=40)
    time.sleep(2)
    for g in session.all:
        g.cmd({"cmd": "key", "key": "Interact", "frames": 2})
    time.sleep(2)
    scenes = {f"{prefix}_first_place": guest, f"{prefix}_third_place": host}
    seen = lambda: all(g.cmd({"cmd": "scene_seen", "id": s})["seen"] and not g.cmd(Q)["scene"] for s, g in scenes.items())
    ok = click_through(session.all, seen, Q)
    for s, g in scenes.items():
        print(f"    {g.name}: {s} seen {g.cmd({'cmd': 'scene_seen', 'id': s})['seen']}, quest {g.cmd(Q)}")
    expect(ok, f"{prefix}: each player got the placement for their own score")
    expect(not host.cmd({"cmd": "scene_seen", "id": f"{prefix}_first_place"})["seen"],
           f"{prefix}: the farmhand's first place is not the host's")
    expect(cal(host) == cal(guest) == c0, f"{prefix}: the festival did not move anybody's day")
