"""The host buys the farm expansion (Ryis, `expand_farm`): the farmhand's
farm is expanded too, and the entry to the new field does not block their
walking (each game blocks it at load while the farm is not expanded)."""
import time

from gametest import expect, settle, until
from gametest.scenarios._night import cal, finish_night, go_home

NAME = "farm_expansion"
TAGS = ("sync", "progress")
PLAYERS = 2
SETUP = "farm"


def run(session):
    session.connect()
    host, guest = session.host, session.guests[0]
    hb, fb = host.cmd({"cmd": "expansion"}), guest.cmd({"cmd": "expansion"})
    print(f"    before: host {hb}, farmhand {fb}")
    expect(not hb["expanded"] and not fb["expanded"], "nobody's farm is expanded yet")
    early = fb["blocked"] == hb["blocked"]
    host.cmd({"cmd": "expand_farm"})
    time.sleep(8)
    h = host.cmd({"cmd": "expansion"})
    now = guest.cmd({"cmd": "expansion"})
    print(f"    the same day: host {h}, farmhand {now}")
    expect(h["expanded"] and h["blocked"] == 0, "the host's field is open")
    go_home(session.all)
    c0 = cal(host)
    for g in session.all:
        g.cmd({"cmd": "bed", "action": "sleep"})
    finish_night(session.all, c0)
    for g in session.all:
        settle(g, 60)
    # The host's morning can still be on its way (slow with several games running).
    until(lambda: guest.cmd({"cmd": "expansion"})["expanded"], "the farmhand's farm to be expanded the next morning", 30)
    after = guest.cmd({"cmd": "expansion"})
    print(f"    next morning: farmhand {after}")
    expect(after["expanded"], "the farmhand's farm is expanded the next morning")
    expect(after["blocked"] == 0, f"the farmhand can walk into the new field ({after['blocked']} cells block)")
    expect(early, f"before the expansion the entry blocks the farmhand as it blocks the host "
                  f"({fb['blocked']} of {hb['blocked']} cells)")
