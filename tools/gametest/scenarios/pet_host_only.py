"""The pet is the host's (MECHANICS.md, Pet: farmhands have none). The host
has seen `pet_arrival`; after a night together the farmhand's game still has
no pet unlocked: the scene is not one of the unlock-only scenes the host
sends (`wu` field `sc`)."""
from gametest import expect, settle
from gametest.scenarios._night import cal, finish_night, go_home

NAME = "pet_host_only"
TAGS = ("progress", "farmhand")
PLAYERS = 2
SETUP = "farm"
C = {"cmd": "pet_monsters"}


def run(session):
    session.connect()
    host, guest = session.host, session.guests[0]
    host.cmd({"cmd": "scene_mark", "id": "pet_arrival"})
    go_home(session.all)
    c0 = cal(host)
    for g in session.all:
        g.cmd({"cmd": "bed", "action": "sleep"})
    finish_night(session.all, c0)
    for g in session.all:
        settle(g)
    h, f = host.cmd(C), guest.cmd(C)
    print(f"    host {h}, farmhand {f}")
    expect(h["pet_unlocked"], "the host has a pet")
    expect(not f["pet_unlocked"], "the farmhand has no pet")
