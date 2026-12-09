"""The Narrows and beach secret caves open with the host's story scenes
(`narrows_secret`, `beach_secret`; world mods on `unlocked_*_secret`). The
farmhand's caves open too (the world mods are shared)."""
import time

from gametest import expect, settle
from gametest.scenarios._night import cal, finish_night, go_home

NAME = "secret_caves_shared"
TAGS = ("progress",)
PLAYERS = 2
SETUP = "farm"
REQS = ("unlocked_narrows_secret", "unlocked_beach_secret")


def run(session):
    session.connect()
    host, guest = session.host, session.guests[0]
    for r in REQS:
        expect(not guest.cmd({"cmd": "req", "id": r})["pass"], f"{r}: closed at first")
    for s in ("narrows_secret", "beach_secret"):
        host.cmd({"cmd": "scene_mark", "id": s})
    go_home(session.all)
    c0 = cal(host)
    for g in session.all:
        g.cmd({"cmd": "bed", "action": "sleep"})
    finish_night(session.all, c0)
    for g in session.all:
        settle(g, 60)
    time.sleep(3)
    for r in REQS:
        expect(host.cmd({"cmd": "req", "id": r})["pass"], f"{r}: open for the host")
        expect(guest.cmd({"cmd": "req", "id": r})["pass"], f"{r}: open for the farmhand")
