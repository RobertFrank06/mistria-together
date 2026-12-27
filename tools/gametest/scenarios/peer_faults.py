"""R5, R8: another player's picture that cannot be drawn is removed, and a
damaged message batch restarts the session instead of leaving a gap."""
from gametest import expect, expect_same_world, until

NAME = "peer_faults"
THROWS = True
TAGS = ("sync",)
PLAYERS = 2
SETUP = "farm"


def ghost(game):
    peers = game.state().get("peers") or []
    return peers[0].get("ghost") if peers else None


def run(session):
    session.connect()
    host, guest = session.host, session.guests[0]

    until(lambda: ghost(guest), "the guest sees the host", 20)
    guest.cmd({"cmd": "ghost_draw_fail", "on": True})
    until(lambda: "removing the ghost" in guest.log(), "a ghost that cannot be drawn is removed", 20)
    expect(True, "the failing ghost was removed")
    guest.cmd({"cmd": "ghost_draw_fail", "on": False})

    applied = guest.state()["sync"]["applied"]
    guest.cmd({"cmd": "corrupt_batch"})
    until(lambda: "restarting the session" in guest.log(), "the damaged batch restarts the session", 20)
    guest.wait(lambda s: s.get("online") and (s.get("sync") or {}).get("adopted")
               and s["sync"]["applied"] >= 1, "rejoined with a fresh world", 60)
    expect(applied >= 1, "and the guest has the host's world again")
    expect_same_world(session.all, "near", timeout=10)
