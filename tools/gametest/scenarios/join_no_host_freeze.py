"""Somebody joining does not freeze the host's game: the snapshot of the farm is
built over several frames, and the guest still gets the same world."""
from gametest import expect, expect_same_world

NAME = "join_no_host_freeze"
TAGS = ("sync",)
PLAYERS = 2
SETUP = "farm"

LIMIT_MS = 250      # a single frame; the whole snapshot takes about 500


def run(session):
    session.connect()
    host = session.host
    sync = host.state()["sync"]
    worst = sync.get("snap_worst_us")
    expect(worst is not None, "the host built a snapshot")
    print(f"longest frame while building it: {worst / 1000:.0f} ms")
    expect(worst <= LIMIT_MS * 1000, f"no long freeze for the host ({worst / 1000:.0f} ms)")
    expect_same_world(session.all, "near", timeout=20)
