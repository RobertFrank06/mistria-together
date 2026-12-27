"""A world that came before the night and could not be loaded in time (a wedding
scene lasts the whole day) is left out in the morning: loading it brought the old
day back, and the wedding a second time."""
from gametest import expect_equal, settle, until
from gametest.scenarios._night import cal, finish_night, go_home

NAME = "old_world_left_out"
TAGS = ("night", "sync")
PLAYERS = 2
SETUP = "farm"


def sync(g):
    return g.state().get("sync") or {}


def run(session):
    session.connect()
    host, guest = session.host, session.guests[0]
    go_home(session.all)
    guest.cmd({"cmd": "hold_apply", "on": True})
    applied = sync(guest)["applied"]
    guest.cmd({"cmd": "resync"})
    until(lambda: sync(guest).get("pending"), "a world waiting in the farmhand's game", 30)
    c0 = cal(host)
    for g in session.all:
        g.cmd({"cmd": "bed", "action": "sleep"})
    # The farmhand is through its summary first; the host still reads its own.
    until(lambda: guest.cmd({"cmd": "summary_next"}) and cal(guest) != cal(host), "the farmhand's new day", 90)
    guest.cmd({"cmd": "hold_apply", "on": False})
    seen = []
    until(lambda: seen.append(cal(guest)) or len(seen) > 12, "a moment in the farmhand's morning", 20)
    expect_equal(set(seen), {c0 + 86400}, "yesterday's world did not bring yesterday back")
    finish_night([host], c0)
    until(lambda: sync(guest).get("applied", 0) > applied, "the host's morning in the farmhand's game", 40)
    for g in session.all:
        settle(g)
    expect_equal((cal(host), cal(guest)), (c0 + 86400, c0 + 86400), "both on the same new day")
