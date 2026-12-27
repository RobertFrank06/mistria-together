"""An engaged farmhand is away on the morning of the wedding: it is put off to a later
day, not lost for good."""
from gametest import dismiss_customization, expect, join_farmhand, settle
from gametest.scenarios._night import cal, finish_night, go_home

NAME = "wedding_missed"
TAGS = ("farmhand", "night")
PLAYERS = 2
MODES = ["new", "title"]


def run(session):
    host, guest = session.host, session.guests[0]
    host.cmd({"cmd": "session_host"})
    host.wait(lambda s: s.get("online"), "host online", 40)
    join_farmhand(session, guest, "Mia")
    dismiss_customization(guest)
    settle(guest, 60)
    guest.cmd({"cmd": "propose"})
    guest.cmd({"cmd": "wedding_tomorrow"})
    w = guest.cmd({"cmd": "wedding_info"})
    expect(w["engaged"] and w["date"] > w["now"], f"engaged, the wedding is tomorrow ({w})")
    guest.cmd({"cmd": "save"})
    guest.cmd({"cmd": "quit_to_title"})
    guest.wait(lambda s: s.get("title"), "the farmhand left", 60)
    go_home([host])
    c0 = cal(host)
    host.cmd({"cmd": "bed", "action": "sleep"})
    finish_night([host], c0)
    settle(host, 60)
    join_farmhand(session, guest, "")
    settle(guest, 60)
    w = guest.cmd({"cmd": "wedding_info"})
    expect(w["engaged"], "the farmhand is still engaged")
    expect(w["now"] == cal(host), "on the host's day")
    expect(w["date"] > w["now"], f"and the wedding is still to come ({w})")
