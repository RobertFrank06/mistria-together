"""X28: a farmhand cannot use the world before the host's first snapshot is in,
and what it changed there never reaches the host.

The guest joins with its snapshot held back (hold_apply). Meanwhile it tries to
use an object (the object.interact override must veto it) and removes one (a
stale change: it must not be sent, and the snapshot restores it). Once the
snapshot is applied the veto is gone.

Without the hold: the first `interact` assertion fails (vetoed is False, so a
harvest or a chest would have given loot the snapshot then undoes). The sent /
host assertions also guard the scan being off before adoption (already true)."""
import time

from gametest import (FARM_ROOM, FARM_X, FARM_Y, dismiss_customization, expect, expect_same_world,
                      teleport, until)

NAME = "farmhand_held_until_snapshot"
TAGS = ("sync", "farmhand")
PLAYERS = 2
SETUP = "farm"


def sync(game):
    return game.state().get("sync") or {}


def run(session):
    host, guest = session.host, session.guests[0]
    host.cmd({"cmd": "session_host"})
    host.wait(lambda s: s.get("online"), "host online", 40)

    guest.cmd({"cmd": "hold_apply", "on": True})
    guest.cmd({"cmd": "title_join", "addr": "127.0.0.1", "name": "Mia"})
    guest.wait(lambda s: s.get("in_world") and (s.get("sync") or {}).get("pending"),
               "the snapshot waiting on the guest", 90)
    dismiss_customization(guest)
    expect(not sync(guest)["adopted"], "the guest is not on the host's world yet")

    objs = [(o["x"], o["y"]) for o in guest.cmd({"cmd": "find"})["objects"]]
    expect(len(objs) >= 1, f"the guest's room has objects ({len(objs)})")

    # 1. Using any object is refused before the snapshot.
    vetoes = [guest.cmd({"cmd": "interact", "x": x, "y": y}).get("vetoed") for x, y in objs]
    expect(all(v is True for v in vetoes), f"the guest cannot use objects before the host's world is in ({vetoes})")

    # A tool swing (axe, hoe) hits nothing either.
    tt = guest.cmd({"cmd": "tool_targets", "x": objs[0][0], "y": objs[0][1]})
    expect(tt["count"] == 0, f"a tool hits nothing before the host's world is in ({tt})")

    # 2. A stale change is not sent.
    sent = sync(guest)["sent"]
    host_received = sync(host)["received"]
    guest.cmd({"cmd": "erase", "x": objs[0][0], "y": objs[0][1]})
    time.sleep(3)
    expect(sync(guest)["sent"] == sent, "the guest did not send its removal")
    expect(sync(host)["received"] == host_received, "the host received nothing from the guest")

    # 3. The snapshot lands: the host's world wins, and the hold is over.
    guest.cmd({"cmd": "hold_apply", "on": False})
    guest.wait(lambda s: (s.get("sync") or {}).get("adopted"), "host world adopted", 40)
    teleport([guest], FARM_ROOM, FARM_X, FARM_Y)
    expect_same_world(session.all, "near", timeout=10)
    objs = [(o["x"], o["y"]) for o in guest.cmd({"cmd": "find"})["objects"]]
    vetoes = [guest.cmd({"cmd": "interact", "x": x, "y": y}).get("vetoed") for x, y in objs]
    expect(any(v is False for v in vetoes), f"objects can be used once the world is adopted ({vetoes})")
    tt = guest.cmd({"cmd": "tool_targets", "x": objs[0][0], "y": objs[0][1]})
    expect(tt["count"] == 1, f"tools work once the world is adopted ({tt})")
