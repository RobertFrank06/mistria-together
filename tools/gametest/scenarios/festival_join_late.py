"""A farmhand who first joins on a festival day (Spring 17) should get the
festival's quest like the host, whose new day started it
(`Festival.new_day`, `associated_quest`). The joiner's game takes the host's
date from the snapshot and runs no new day of its own (docs/MECHANICS.md,
"Joining on a festival day"). Written to check that; it may fail today."""
from gametest import dismiss_customization, expect, join_farmhand, settle
from gametest.scenarios._night import cal, finish_night, go_home

NAME = "festival_join_late"
TAGS = ("progress", "farmhand")
PLAYERS = 2
QUEST = "the_spring_festival"
DAY = 15   # Spring 16; the host's night brings Spring 17


def run(session):
    host, guest = session.host, session.guests[0]
    host.cmd({"cmd": "session_host"})
    host.wait(lambda s: s.get("online"), "host online", 40)
    host.cmd({"cmd": "calendar", "day": DAY})
    go_home([host])
    c0 = cal(host)
    host.cmd({"cmd": "bed", "action": "sleep"})
    finish_night([host], c0)
    settle(host, 60)
    h = host.cmd({"cmd": "quest", "id": QUEST})
    expect(h["active"] or h["done"], f"the host has {QUEST} on the festival day ({h})")
    join_farmhand(session, guest, "Mia")
    dismiss_customization(guest)
    settle(guest, 60)
    expect(cal(guest) == cal(host), "the joiner is on the festival day")
    g = guest.cmd({"cmd": "quest", "id": QUEST})
    expect(g["active"] or g["done"], f"the late joiner has {QUEST} too ({g})")
