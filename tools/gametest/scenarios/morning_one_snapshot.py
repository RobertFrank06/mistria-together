"""After a night both slept through, the host sends each guest one world
snapshot, not two: also when the guest finishes its own overnight summary more
than 300 frames after the host woke, while the morning snapshot is already
waiting on it."""
from gametest import expect, expect_equal, until
from gametest.scenarios._night import cal, finish_night, go_home

NAME = "morning_one_snapshot"
TAGS = ("night",)
PLAYERS = 2


def frames(game, n, what):
    f0 = game.state()["frame"]
    game.wait(lambda s: s.get("frame", 0) >= f0 + n, what, 30 + n / 20)


def run(session):
    session.connect()
    host, guest = session.host, session.guests[0]
    go_home(session.all)
    frames(host, 360, "the join's snapshot traffic to be over")
    c0 = cal(host)
    snaps0 = host.state()["sync"]["snaps"]
    applied0 = guest.state()["sync"]["applied"]
    guest.cmd({"cmd": "bed", "action": "sleep"})
    host.cmd({"cmd": "bed", "action": "sleep"})
    host.wait(lambda s: (s.get("night") or {}).get("eod_button"), "the host's summary", 60)
    guest.wait(lambda s: (s.get("night") or {}).get("eod_button"), "the guest's summary", 60)
    finish_night([host], c0)
    expect(cal(guest) == c0, "the guest is still at its summary when the host is awake")
    frames(host, 420, "the host to be awake for over 6 s")
    expect_equal(host.state()["sync"]["snaps"] - snaps0, 1, "one morning snapshot sent while the guest sleeps")
    finish_night([guest], c0)
    until(lambda: (guest.state().get("sync") or {}).get("applied", 0) > applied0, "the guest has the host's morning", 40)
    frames(host, 420, "a second snapshot, were one asked for")   # nothing must happen
    expect_equal(host.state()["sync"]["snaps"] - snaps0, 1, "the guest got one snapshot for this morning")
