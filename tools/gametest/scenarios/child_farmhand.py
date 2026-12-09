"""A married farmhand's child arrives: the stork's delivery scene plays on
waking. The child is the farmhand's own; both games reach the same day. The
morning wait popup (TODO 1g) is pressed away as a player would."""
import time

from gametest import expect
from gametest.scenarios._night import cal, go_home

NAME = "child_farmhand"
TAGS = ("night", "scene")
PLAYERS = 2
SETUP = "farm"
# Long, and the stork scene never ends with the shortcut spouse (the same on
# the host: the spouse was never really wed), so the scene's own end is not
# checked. Run it by name.
MANUAL = True
C = {"cmd": "children"}


def run(session):
    session.connect()
    host, guest = session.host, session.guests[0]
    guest.cmd({"cmd": "child_tomorrow", "spouse": True})
    go_home(session.all)
    c0 = cal(host)
    for g in session.all:
        g.cmd({"cmd": "bed", "action": "sleep"})
    deadline = time.time() + 300
    popups = 0
    while time.time() < deadline:
        c = guest.cmd(C)
        if c["count"] >= 1 and not c["scene"] and cal(guest) > c0 and cal(host) > c0 and not c["popup"]:
            break
        for g in session.all:
            g.cmd({"cmd": "summary_next"})
        if not guest.cmd({"cmd": "textbox_next"})["open"] and c["popup"]:
            popups += 1
            guest.cmd({"cmd": "popup_close"})
        time.sleep(1)
    c = guest.cmd(C)
    print(f"    farmhand {c}, popups pressed {popups}, host {host.cmd(C)}, days {cal(host)} {cal(guest)}")
    expect(c["count"] == 1 and not c["pending"], "the farmhand has their child")
    expect(host.cmd(C)["count"] == 0, "the host has no child")
    expect(cal(guest) == cal(host) == c0 + 86400, "both on the same day")
