"""A farmhand away over New Year can buy again what shops sell once a year, and one away
since the day of a festival is not still at it (quest, partner)."""
from gametest import dismiss_customization, expect, expect_equal, join_farmhand, settle
from gametest.scenarios._night import cal, finish_night, go_home

NAME = "rejoin_new_year"
TAGS = ("farmhand", "clock")
PLAYERS = 2
MODES = ["new", "title"]
Q = {"cmd": "quest", "id": "the_harvest_festival"}


def on_day(session, day):
    for g in session.all:
        g.cmd({"cmd": "calendar", "day": day})


def leave_and_return(session):
    host, guest = session.host, session.guests[0]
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
    expect_equal(cal(guest), cal(host), "on the host's new day")


def run(session):
    host, guest = session.host, session.guests[0]
    host.cmd({"cmd": "session_host"})
    host.wait(lambda s: s.get("online"), "host online", 40)
    join_farmhand(session, guest, "Mia")
    dismiss_customization(guest)
    settle(guest, 60)
    # The day of the Harvest Festival.
    on_day(session, 65)
    guest.cmd({"cmd": "quest_start", "id": "the_harvest_festival"})
    guest.cmd({"cmd": "festival_partner", "set": True})
    leave_and_return(session)
    expect(not guest.cmd({"cmd": "festival_partner"})["partner"], "nobody's partner for a festival that is over")
    q = guest.cmd(Q)
    expect(not q["active"], f"nor its quest open ({q})")
    # The last day of the year.
    on_day(session, 111)
    ban = {"cmd": "yearly_ban", "item": "turnip"}
    expect(guest.cmd({**ban, "set": True})["banned"], "bought for this year")
    leave_and_return(session)
    expect_equal(guest.cmd({"cmd": "calendar"})["year"], host.cmd({"cmd": "calendar"})["year"], "next year")
    expect(not guest.cmd(ban)["banned"], "to be had again in the new year")
