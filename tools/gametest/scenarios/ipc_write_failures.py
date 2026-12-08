"""N6: when message batches cannot be written for over a second, the game does
not run on with a gap: it restarts the session and gets the host's world again."""
from gametest import expect, expect_same_world, until

NAME = "ipc_write_failures"
TAGS = ("sync",)
PLAYERS = 2
SETUP = "farm"


def run(session):
    session.connect()
    guest = session.guests[0]
    player = guest.state()["self_id"]
    # The guest keeps sending (pose, gold) every frame: these all fail.
    guest.cmd({"cmd": "ipc_fail", "count": 120})
    # The guest gives up after 60 failed writes, and a write is only tried when
    # something is queued: an idle guest queues a pose only now and then, so
    # this can take a minute, not a second.
    # The offline moment is too short to catch: look for the restart itself and
    # for the new player number the rejoin brings.
    until(lambda: "restarting the session" in guest.log(), "the guest drops the broken session", 90)
    guest.wait(lambda s: s.get("online") and s.get("self_id") != player
               and (s.get("sync") or {}).get("adopted"), "guest back with the host's world", 60)
    expect(guest.state()["sync"]["applied"] >= 1, "a fresh snapshot was applied")
    expect_same_world(session.all, "near", timeout=10)
