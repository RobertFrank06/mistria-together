"""The host's new day grows forage, dig spots, the townsfolk's farm plots
and grass and debris in every room; the farmhand gets them in the morning
snapshot. After two nights both see the same town, beach and roads."""
import time

from gametest import expect_same_world, settle, teleport
from gametest.scenarios._night import cal, finish_night, go_home

NAME = "town_after_night"
TAGS = ("night", "sync")
PLAYERS = 2
SETUP = "farm"
ROOMS = (("town", 800, 800), ("beach", 600, 300), ("eastern_road", 500, 500), ("western_ruins", 500, 500))


def run(session):
    session.connect()
    host = session.host
    for _ in range(2):
        go_home(session.all)
        c0 = cal(host)
        for g in session.all:
            g.cmd({"cmd": "bed", "action": "sleep"})
        finish_night(session.all, c0)
        for g in session.all:
            settle(g, 60)
    for room, x, y in ROOMS:
        teleport(session.all, room, x, y, timeout=40)
        time.sleep(2)
        expect_same_world(session.all, "grid", timeout=20)
