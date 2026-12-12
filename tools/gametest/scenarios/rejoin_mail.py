"""Letters after a rejoin: each morning the game adds every letter whose
requirements now pass (`Inbox.on_new_day`, NewDay.gml:192). Errol's museum
letter comes on spring 2 (`reached_date`, which means "on or after"). A
farmhand who left on spring 1 and comes back on the host's spring 2 skipped
that morning: in a solo game the letter would be in their mailbox. Checks
that it is there on the day they come back, and prints whether it at least
comes the next morning (docs/MECHANICS.md, "Rejoining after the host played
days alone")."""
import time

from gametest import dismiss_customization, expect, join_farmhand, settle
from gametest.scenarios._night import cal, finish_night, go_home

NAME = "rejoin_mail"
TAGS = ("farmhand", "night")
PLAYERS = 2
LETTER = "museum_donation_wanted"


def has(g):
    return LETTER in g.cmd({"cmd": "inbox"})["letters"]


def night(gs):
    go_home(gs)
    c0 = cal(gs[0])
    for g in gs:
        g.cmd({"cmd": "bed", "action": "sleep"})
    finish_night(gs, c0)
    for g in gs:
        settle(g, 60)
    return c0


def run(session):
    host, guest = session.host, session.guests[0]
    host.cmd({"cmd": "session_host"})
    host.wait(lambda s: s.get("online"), "host online", 40)
    join_farmhand(session, guest, "Mia")
    dismiss_customization(guest)
    settle(guest, 60)
    expect(not has(guest), "no museum letter on spring 1")
    guest.cmd({"cmd": "save"})
    time.sleep(1)
    guest.cmd({"cmd": "quit_to_title"})
    guest.wait(lambda s: s.get("title"), "the farmhand left", 60)
    c0 = night([host])
    expect(has(host), "the host got the museum letter on spring 2")
    join_farmhand(session, guest, "")
    settle(guest, 60)
    expect(cal(guest) == cal(host) != c0, "the farmhand is on the host's new day")
    on_day = has(guest)
    print(f"    on coming back on spring 2 the farmhand has the letter: {on_day}")
    night(session.all)
    late = has(guest)
    print(f"    the next morning: {late}")
    expect(late, "the museum letter comes at least the next morning")
    expect(on_day, "the farmhand has the spring 2 letter on the day they come back")
