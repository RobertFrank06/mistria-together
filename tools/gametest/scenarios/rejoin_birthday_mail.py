"""A farmhand's birthday letters (`is_player_birthday`) are tied to one day. A
farmhand who left on Spring 20 and comes back on Spring 23, after the host
slept through the default birthday (Spring 22), should have the letters the
host got that morning: the catch-up looks at each skipped day
(`mt_sync_catch_up_morning`)."""
import time

from gametest import dismiss_customization, expect, join_farmhand, settle
from gametest.scenarios._night import cal, finish_night, go_home

NAME = "rejoin_birthday_mail"
TAGS = ("farmhand", "night")
PLAYERS = 2


def letters(g):
    return set(g.cmd({"cmd": "inbox"})["letters"])


def night(g):
    go_home([g])
    c0 = cal(g)
    g.cmd({"cmd": "bed", "action": "sleep"})
    finish_night([g], c0)
    settle(g, 60)


def run(session):
    host, guest = session.host, session.guests[0]
    host.cmd({"cmd": "session_host"})
    host.wait(lambda s: s.get("online"), "host online", 40)
    host.cmd({"cmd": "calendar", "day": 19})   # Spring 20
    join_farmhand(session, guest, "Mia")
    dismiss_customization(guest)
    settle(guest, 60)
    # Adeline's birthday letter needs four hearts with her.
    for g in (host, guest):
        g.cmd({"cmd": "npc_heart_level", "npc": "adeline", "level": 4})
    guest.cmd({"cmd": "save"})
    time.sleep(1)
    guest.cmd({"cmd": "quit_to_title"})
    guest.wait(lambda s: s.get("title"), "the farmhand left", 60)
    before = letters(host)
    night(host)   # Spring 21
    night(host)   # Spring 22: the birthday
    birthday = letters(host) - before
    night(host)   # Spring 23
    expect("ari_birthday_adeline" in birthday, f"the host got a birthday letter on Spring 22 ({sorted(birthday)})")
    join_farmhand(session, guest, "")
    settle(guest, 60)
    expect(cal(guest) == cal(host), "the farmhand is on the host's day")
    mine = letters(guest)
    missing = sorted(n for n in birthday if n.startswith("ari_birthday") and n not in mine)
    expect(not missing, f"the farmhand has the birthday letters they skipped (missing {missing})")
