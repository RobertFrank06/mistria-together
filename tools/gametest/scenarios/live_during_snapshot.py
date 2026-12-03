"""R2: changes made while a world snapshot is on its way (the guest has not
applied it yet) survive it, on the first join and on a later snapshot."""
import time

from gametest import (FARM_ROOM, FARM_X, FARM_Y, dismiss_customization, expect, expect_same_world,
                      teleport, until)

NAME = "live_during_snapshot"
TAGS = ("sync",)
PLAYERS = 2
SETUP = "farm"


def sync(game):
    return game.state().get("sync") or {}


def lines(game):
    return game.cmd({"cmd": "digest", "scope": "near", "radius": 14})["lines"]


def present(game, x, y):
    return any(l.split("#")[0].endswith(f"@{x},{y}") for l in lines(game))


def objects(game):
    """(x, y) of the objects near the player."""
    out = []
    for line in lines(game):
        head = line.split("#")[0]
        if not head.startswith("soil@"):
            x, y = head.split("@")[1].split(",")
            out.append((int(x), int(y)))
    return out


def run(session):
    host, guest = session.host, session.guests[0]
    host.cmd({"cmd": "session_host"})
    host.wait(lambda s: s.get("online"), "host online", 40)
    targets = objects(host)
    expect(len(targets) >= 3, f"three objects near the start ({len(targets)})")

    # First join: the guest receives the snapshot but does not apply it yet.
    guest.cmd({"cmd": "hold_apply", "on": True})
    guest.cmd({"cmd": "title_join", "addr": "127.0.0.1", "name": "Mia"})
    guest.wait(lambda s: s.get("in_world") and (s.get("sync") or {}).get("pending"),
               "the snapshot waiting on the guest", 90)
    dismiss_customization(guest)
    ax, ay = targets[0]
    host.cmd({"cmd": "erase", "x": ax, "y": ay})
    time.sleep(1.5)   # the change reaches the guest, which has nothing to apply it to yet
    guest.cmd({"cmd": "hold_apply", "on": False})
    guest.wait(lambda s: (s.get("sync") or {}).get("adopted"), "host world adopted", 40)
    teleport([guest], FARM_ROOM, FARM_X, FARM_Y)
    expect_same_world(session.all, "near", timeout=10)
    expect(not present(guest, ax, ay), "the guest has the removal made during its first snapshot")

    # A later snapshot: both change something while it waits to be applied.
    applied = sync(guest)["applied"]
    guest.cmd({"cmd": "hold_apply", "on": True})
    guest.cmd({"cmd": "resync"})
    guest.wait(lambda s: (s.get("sync") or {}).get("pending"), "the second snapshot waiting", 40)
    (bx, by), (cx, cy) = targets[1], targets[2]
    host.cmd({"cmd": "erase", "x": bx, "y": by})
    sent = sync(guest)["sent"]
    guest.cmd({"cmd": "erase", "x": cx, "y": cy})
    guest.wait(lambda s: s["sync"]["sent"] > sent, "the guest reports its removal", 10)
    until(lambda: not present(guest, bx, by) and not present(host, cx, cy), "both removals arrived", 10)
    guest.cmd({"cmd": "hold_apply", "on": False})
    guest.wait(lambda s: s["sync"]["applied"] > applied, "the second snapshot applied", 40)
    expect_same_world(session.all, "near", timeout=10)
    expect(not present(guest, bx, by), "the host's removal survives the snapshot")
    expect(not present(guest, cx, cy), "the guest's own removal survives the snapshot")
    expect(not present(host, cx, cy), "and the host still has it removed")
