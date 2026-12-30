"""Whoever is at the overnight summary is not in the place it left (a monster of a mine floor
would wait for that player for ever)."""
from gametest import expect, until
from gametest.scenarios._night import cal, finish_night, go_home

NAME = "summary_not_here"
TAGS = ("night", "mines")
PLAYERS = 2
SETUP = "farm"


def loc(g):
    p = g.state().get("peers", [])
    return p[0]["loc"] if p else None


def run(session):
    session.connect()
    host, guest = session.host, session.guests[0]
    go_home(session.all)
    until(lambda: loc(host) and loc(guest), "both to know where the other is", 10)
    c0 = cal(host)
    for g in session.all:
        g.cmd({"cmd": "bed", "action": "sleep"})
    until(lambda: loc(host) == "" and loc(guest) == "", "both to be nowhere at the summary", 40)
    finish_night(session.all, c0)
    until(lambda: loc(host) and loc(guest), "both to be back in the morning", 30)
    for g in session.all:
        expect(not g.state()["tick_errors"], f"no errors on {g.name}")
