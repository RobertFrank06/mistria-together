"""A farmhand marries (the wedding plays on waking, ends their day) and then
has a child (the stork's delivery scene on waking). Spouse and child are the
farmhand's own; the host plays on; both games keep one calendar. The
morning wait popup (TODO 1g) is pressed away as a player would."""
import time

from gametest import expect, settle
from gametest.scenarios._night import cal, go_home

NAME = "child_farmhand"
TAGS = ("night", "scene")
PLAYERS = 2
SETUP = "farm"
MANUAL = True   # two long scripted mornings; run it by name
C = {"cmd": "children"}


def drive(session, done, timeout=700):
    """Play the farmhand's morning: summaries, lines and answers, popups,
    the outfit screen; the host sleeps once the farmhand's day is over."""
    host, guest = session.host, session.guests[0]
    deadline = time.time() + timeout
    host_slept = False
    while time.time() < deadline:
        if done():
            return True
        for g in session.all:
            g.cmd({"cmd": "summary_next"})
        c = guest.cmd(C)
        if c["outfit"]:
            guest.cmd({"cmd": "outfit_ok"})
        elif not guest.cmd({"cmd": "textbox_next"})["open"] and c["popup"]:
            guest.cmd({"cmd": "popup_close"})
        gn = guest.cmd({"cmd": "night_state"})
        if gn.get("held") and not host_slept and host.state().get("in_world"):
            go_home([host])
            host.cmd({"cmd": "bed", "action": "sleep"})
            host_slept = True
        time.sleep(1)
    return done()


def night_into(session, c0, done):
    # Morning lines ("I overslept...") and popups left open block walking home.
    for _ in range(15):
        for g in session.all:
            if not g.cmd({"cmd": "textbox_next"})["open"]:
                g.cmd({"cmd": "popup_close"})
        time.sleep(0.5)
    for g in session.all:
        settle(g, 60)
    go_home(session.all)
    for g in session.all:
        g.cmd({"cmd": "bed", "action": "sleep"})
    return drive(session, done)


def run(session):
    session.connect()
    host, guest = session.host, session.guests[0]
    guest.cmd({"cmd": "wedding_tomorrow"})
    c0 = cal(host)
    # Wedding morning: the farmhand marries, their day ends, then a shared night.
    wed = night_into(session, c0, lambda: guest.cmd(C)["spouse"] != "" and cal(host) == cal(guest) == c0 + 2 * 86400
                     and not guest.cmd(C)["scene"])
    print(f"    after the wedding: farmhand {guest.cmd(C)}, host {host.cmd(C)}, days {cal(host)} {cal(guest)}")
    expect(wed, "the farmhand married and both reached the day after")
    expect(host.cmd(C)["spouse"] == "", "the host is not married")
    c1 = cal(host)
    guest.cmd({"cmd": "child_tomorrow"})
    # The stork scene stops after the birth in the rig even in a solo game
    # with the mod offline (2026-12-10), so its end is not waited for.
    born = night_into(session, c1, lambda: guest.cmd(C)["count"] == 1
                      and cal(host) == cal(guest) == c1 + 86400)
    print(f"    after the birth: farmhand {guest.cmd(C)}, host {host.cmd(C)}, days {cal(host)} {cal(guest)}")
    expect(born, "the farmhand's child arrived, both on the same day")
    expect(host.cmd(C)["count"] == 0, "the host has no child")
