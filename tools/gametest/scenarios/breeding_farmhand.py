"""The farmhand gives the breeding treats to a hen and a rooster of the shared
coop: the host's new day starts the egg (the animals are the host's)."""
import time

from gametest import expect, settle
from gametest.scenarios._night import cal, finish_night, go_home

NAME = "breeding_farmhand"
TAGS = ("animals",)
PLAYERS = 2
SETUP = "farm"
MANUAL = True   # a known gap (TODO.md 1f); run it by name


def night(session):
    go_home(session.all)
    c0 = cal(session.host)
    for g in session.all:
        g.cmd({"cmd": "bed", "action": "sleep"})
    finish_night(session.all, c0)
    for g in session.all:
        settle(g, 60)


def run(session):
    session.connect()
    host, guest = session.host, session.guests[0]
    host.cmd({"cmd": "animal_add"})
    host.cmd({"cmd": "animal_rooster"})
    night(session)   # the farmhand gets the coop with the morning snapshot
    expect(guest.cmd({"cmd": "animals"})["count"] >= 2, "the farmhand has both chickens")
    for g in session.all:
        g.cmd({"cmd": "animal_ready"})
    guest.cmd({"cmd": "animal_pair"})
    time.sleep(5)
    print(f"    after the treats: host {host.cmd({'cmd': 'breeding'})}, farmhand {guest.cmd({'cmd': 'breeding'})}")
    night(session)
    h, f = host.cmd({"cmd": "breeding"}), guest.cmd({"cmd": "breeding"})
    print(f"    next morning: host {h}, farmhand {f}")
    expect(h["fetuses"] >= 1, "the host's coop incubates the egg")
    expect(f["fetuses"] == h["fetuses"], "the farmhand's coop shows the same")
