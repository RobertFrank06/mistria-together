"""The Shooting Star Festival (Summer 28) ends the day with a scene on the
summit (`shooting_star_solo`, `ends_day`). A farmhand who watches the stars
waits at the summary while the host still plays; the night runs when the
host sleeps."""
import time

from gametest import expect, teleport
from gametest.scenarios._night import cal, finish_night, go_home

NAME = "night_festival_scene"
TAGS = ("night", "progress")
PLAYERS = 2
SETUP = "farm"


def run(session):
    session.connect()
    host, guest = session.host, session.guests[0]
    for g in session.all:
        g.cmd({"cmd": "calendar", "day": 55})   # Summer 28
    time.sleep(1)
    teleport([guest], "summit", 400, 400, timeout=40)
    c0 = cal(host)
    # On the summit the game puts down a trigger for the scene; the player
    # starts it with Interact, as in play.
    time.sleep(1)
    guest.cmd({"cmd": "key", "key": "Interact", "frames": 2})
    # Click through its lines only while it plays (paused), so a press can
    # never start it again once it is over.
    deadline = time.time() + 90
    time.sleep(1)
    while time.time() < deadline:
        s = guest.state()
        if (s.get("night") or {}).get("eod") or not s.get("in_world"):
            break
        if s.get("paused"):
            guest.cmd({"cmd": "key", "key": "Interact", "frames": 2})
        time.sleep(0.3)
    guest.wait(lambda s: (s.get("night") or {}).get("eod"), "the scene ends the farmhand's day", 60)
    time.sleep(3)   # nobody must move on alone
    expect(cal(guest) == c0 and cal(host) == c0, "nobody moved on alone")
    expect(guest.cmd({"cmd": "night_state"})["held"], "the farmhand waits at the summary")
    hs = host.state()
    expect(hs.get("in_world") and not hs.get("paused"), "the host still plays")
    go_home([host])
    host.cmd({"cmd": "bed", "action": "sleep"})
    finish_night(session.all, c0)
    expect(cal(guest) == cal(host) == c0 + 86400, "both moved to the next day together")
