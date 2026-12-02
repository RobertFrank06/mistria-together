"""N6: when message batches cannot be written for over a second, the game does
not run on with a gap: it restarts the session and gets the host's world again."""
from gametest import expect, expect_same_world

NAME = "ipc_write_failures"
TAGS = ("sync",)
PLAYERS = 2
SETUP = "farm"


def run(session):
    session.connect()
    guest = session.guests[0]
    applied = guest.state()["sync"]["applied"]
    # The guest keeps sending (pose, gold) every frame: these all fail.
    guest.cmd({"cmd": "ipc_fail", "count": 120})
    guest.wait(lambda s: not s.get("online"), "the guest dropped the broken session", 20)
    guest.wait(lambda s: s.get("online") and (s.get("sync") or {}).get("adopted"), "guest back with the host's world", 60)
    expect(guest.state()["sync"]["applied"] >= 1, f"a fresh snapshot was applied (before: {applied})")
    expect_same_world(session.all, "near", timeout=10)
