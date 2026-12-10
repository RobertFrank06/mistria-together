"""The beach fish trap is one trap: once the host baits it, the farmhand
finds it baited too (and so cannot bait it a second time for a second haul);
once the farmhand empties it, it is empty for the host too."""
import time

from gametest import expect, settle
from gametest.scenarios._night import cal, finish_night, go_home

NAME = "fish_trap_once"
TAGS = ("sync", "items")
PLAYERS = 2
SETUP = "farm"


def run(session):
    session.connect()
    host, guest = session.host, session.guests[0]
    host.cmd({"cmd": "fish_trap", "bait": True})
    go_home(session.all)
    c0 = cal(host)
    for g in session.all:
        g.cmd({"cmd": "bed", "action": "sleep"})
    finish_night(session.all, c0)
    for g in session.all:
        settle(g, 60)
    h, f = host.cmd({"cmd": "fish_trap"}), guest.cmd({"cmd": "fish_trap"})
    print(f"    next morning: host {h}, farmhand {f}")
    expect(h["baited"], "the host's trap is baited")
    expect(f["baited"], "the farmhand sees the trap baited")
    guest.cmd({"cmd": "fish_trap", "open": True})
    deadline = time.time() + 10
    while time.time() < deadline and host.cmd({"cmd": "fish_trap"})["baited"]:
        time.sleep(0.5)
    expect(not host.cmd({"cmd": "fish_trap"})["baited"], "the farmhand emptied it: the host's trap is empty too")
