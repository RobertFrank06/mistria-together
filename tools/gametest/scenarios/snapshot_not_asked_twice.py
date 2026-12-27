"""While a received snapshot waits on a guest and cannot be applied yet, the
guest does not ask the host for another one every 10 s; once it can, the
waiting snapshot is applied."""
from gametest import expect_equal

NAME = "snapshot_not_asked_twice"
TAGS = ("sync",)
PLAYERS = 2
SETUP = "farm"


def run(session):
    session.connect()
    host, guest = session.host, session.guests[0]
    applied = guest.state()["sync"]["applied"]
    guest.cmd({"cmd": "hold_apply", "on": True})
    guest.cmd({"cmd": "resync"})
    guest.wait(lambda s: (s.get("sync") or {}).get("pending"), "the snapshot waiting on the guest", 40)
    snaps = host.state()["sync"]["snaps"]
    f0 = guest.state()["frame"]
    # Nothing must happen: 25 s of guest frames, past two 10 s re-ask periods.
    guest.wait(lambda s: s.get("frame", 0) >= f0 + 1500, "25 s with the snapshot held", 120)
    expect_equal(guest.state()["sync"]["applied"], applied, "the snapshot is still held")
    expect_equal(host.state()["sync"]["snaps"], snaps, "the host sent no further snapshot while one waits")
    guest.cmd({"cmd": "hold_apply", "on": False})
    guest.wait(lambda s: s["sync"]["applied"] > applied, "the waiting snapshot applied", 40)
