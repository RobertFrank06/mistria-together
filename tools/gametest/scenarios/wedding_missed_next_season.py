"""As wedding_missed, over the end of a season: the days are counted from the start of
the farm, not from the start of the season, where the first of summer comes "before"
the last of spring."""
from gametest import dismiss_customization, expect, join_farmhand, settle
from gametest.scenarios._night import cal, finish_night, go_home

NAME = "wedding_missed_next_season"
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
    for g in session.all:
        g.cmd({"cmd": "calendar", "day": 27})
    guest.cmd({"cmd": "propose"})
    guest.cmd({"cmd": "wedding_tomorrow"})
    guest.cmd({"cmd": "save"})
    guest.cmd({"cmd": "quit_to_title"})
    guest.wait(lambda s: s.get("title"), "the farmhand left", 60)
    go_home([host])
    c0 = cal(host)
    host.cmd({"cmd": "bed", "action": "sleep"})
    finish_night([host], c0)
    settle(host, 60)
    expect(host.cmd({"cmd": "calendar"})["season"] == 1, "summer on the host's farm")
    join_farmhand(session, guest, "")
    settle(guest, 60)
    w = guest.cmd({"cmd": "wedding_info"})
    expect(w["engaged"], "the farmhand is still engaged")
    expect(w["now"] == cal(host), "on the host's day")
    expect(guest.cmd({"cmd": "calendar"})["season"] == 1, "which is in summer")
    expect(w["date"] > w["now"], f"and the wedding is still to come ({w})")
