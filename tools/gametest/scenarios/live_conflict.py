"""Two players change the same thing before either has seen the other's change:
the host's order wins on every game (DESIGN.md sections 2 and 13). One guest
holds back incoming world changes to make the conflict certain."""
import time

from gametest import expect, expect_same_world

NAME = "live_conflict"
TAGS = ("sync",)
PLAYERS = 3
SETUP = "farm"


def lines(game):
    return game.cmd({"cmd": "digest", "scope": "near", "radius": 14})["lines"]


def at(game, x, y):
    """The digest line of the object whose footprint starts at (x, y)."""
    return next((l for l in lines(game) if l.split("#")[0].endswith(f"@{x},{y}")), None)


def sturdy_objects(game):
    """(x, y) of objects that survive two hits, close enough to the player that
    every game watches them for damage."""
    out = []
    for line in game.cmd({"cmd": "digest", "scope": "near", "radius": 8})["lines"]:
        head, tail = line.split("#", 1)
        hp = tail.split("/")[0]
        if head.startswith("soil@") or not hp.replace(".", "").isdigit() or float(hp) < 3:
            continue
        x, y = head.split("@")[1].split(",")
        out.append((int(x), int(y)))
    return out


def run(session):
    session.connect()
    host, first, second = session.host, session.guests[0], session.guests[1]
    expect_same_world(session.all, "near", timeout=10)
    targets = sturdy_objects(host)
    expect(len(targets) >= 2, f"two sturdy objects near the start ({len(targets)})")
    (ax, ay), (bx, by) = targets[0], targets[1]
    time.sleep(3)  # every game has taken its copy of the objects

    # The host removes an object; a guest that has not seen that hits it.
    first.cmd({"cmd": "hold_world", "on": True})
    host.cmd({"cmd": "erase", "x": ax, "y": ay})
    time.sleep(2)
    expect(at(first, ax, ay) is not None, "the first guest has not seen the removal yet")
    sent = first.state()["sync"]["sent"]
    first.cmd({"cmd": "hit", "x": ax, "y": ay})
    first.wait(lambda s: s["sync"]["sent"] > sent, "the guest reports its hit", 10)
    time.sleep(1)
    first.cmd({"cmd": "hold_world", "on": False})
    expect_same_world(session.all, "near", timeout=10)
    expect(at(host, ax, ay) is None, "the removed object stays removed")

    # Both damage the same object; the host's change came first.
    first.cmd({"cmd": "hold_world", "on": True})
    host.cmd({"cmd": "hit", "x": bx, "y": by})
    time.sleep(2)
    hosts_version = at(host, bx, by)
    first.cmd({"cmd": "hit", "x": bx, "y": by})
    first.cmd({"cmd": "hit", "x": bx, "y": by})
    time.sleep(2)
    first.cmd({"cmd": "hold_world", "on": False})
    expect_same_world(session.all, "near", timeout=10)
    expect(at(first, bx, by) == hosts_version, f"the host's version wins ({hosts_version})")

    # A guest's change that conflicts with nothing still reaches the other guest.
    second.cmd({"cmd": "erase", "x": bx, "y": by})
    expect_same_world(session.all, "near", timeout=10)
    expect(at(first, bx, by) is None, "a guest's change reaches the other guest")
