"""A farmhand plays the day before a festival, leaves, and the host sleeps
alone into the festival day (Spring 17). When the farmhand comes back it
should have the festival's quest, as it would had it slept with the host
(docs/MECHANICS.md, "Rejoining after the host played days alone"). Written
to check that; it may fail today."""
from gametest import dismiss_customization, expect, join_farmhand, settle
from gametest.scenarios._night import cal, finish_night, go_home

NAME = "festival_rejoin_late"
TAGS = ("progress", "farmhand")
PLAYERS = 2
QUEST = "the_spring_festival"
DAY = 15   # Spring 16


def run(session):
    host, guest = session.host, session.guests[0]
    host.cmd({"cmd": "session_host"})
    host.wait(lambda s: s.get("online"), "host online", 40)
    host.cmd({"cmd": "calendar", "day": DAY})
    join_farmhand(session, guest, "Mia")
    dismiss_customization(guest)
    settle(guest, 60)
    guest.cmd({"cmd": "save"})
    guest.cmd({"cmd": "quit_to_title"})
    guest.wait(lambda s: s.get("title"), "the farmhand left", 60)
    go_home([host])
    c0 = cal(host)
    host.cmd({"cmd": "bed", "action": "sleep"})
    finish_night([host], c0)
    settle(host, 60)
    h = host.cmd({"cmd": "quest", "id": QUEST})
    expect(h["active"] or h["done"], f"the host has {QUEST} ({h})")
    join_farmhand(session, guest, "")
    settle(guest, 60)
    expect(cal(guest) == cal(host), "the farmhand is on the festival day")
    g = guest.cmd({"cmd": "quest", "id": QUEST})
    expect(g["active"] or g["done"], f"the returning farmhand has {QUEST} too ({g})")
