"""Two players fell the same tree or break the same rock before either has heard of
the other's blow, with the game's own axe and pick: what falls out of it lies there
once, not twice. A tree drops its wood only when it hits the ground."""
import threading
import time

from gametest import Failure, expect, expect_same_world, until

NAME = "fell_at_once"
TAGS = ("sync", "items")
PLAYERS = 2
SETUP = "farm"


def targets(g):
    """Roots of the grown trees and of the sturdy rocks and stumps about, nearest first."""
    me = g.state()
    trees, others = [], []
    for line in g.cmd({"cmd": "digest", "scope": "near", "radius": 24})["lines"]:
        head, tail = line.split("#", 1)
        hp = tail.split("/")[0]
        if head.startswith("soil@") or not hp.replace(".", "").isdigit() or float(hp) < 3:
            continue
        x, y = map(int, head.split("@")[1].split(","))
        far = abs(x * 8 - me["x"]) + abs(y * 8 - me["y"])
        if far < 110:
            continue    # the player would draw in what falls out
        kind = trees if "tree" in head else others
        kind.append((far, x, y, head.split("@")[0]))
    return [t[1:] for t in sorted(trees)], [t[1:] for t in sorted(others)]


def owners(g):
    """The players whose blows the things on the ground came out of."""
    return sorted({i["gid"].split("-")[0] for i in g.cmd({"cmd": "items_near"})["items"]})


def clear(session):
    for g in session.all:
        g.cmd({"cmd": "items_clear"})
    until(lambda: not any(owners(g) for g in session.all), "the ground to be bare", 5)


def once(session, what):
    """What fell is one player's, and the same for both."""
    host, guest = session.all
    time.sleep(2.5)
    try:
        until(lambda: owners(host) == owners(guest), "the same drops for both", 5)
    except Failure:
        for g in session.all:
            print(f"    {g.name} has {[(i['gid'], i['o'], i['item'], i['x'], i['y']) for i in g.cmd({'cmd': 'items_near'})['items']]}", flush=True)
        raise
    got = owners(host)
    if len(got) > 1:
        print(f"    {[(i['gid'], i['o'], i['item'], i['x'], i['y']) for i in host.cmd({'cmd': 'items_near'})['items']]}", flush=True)
    expect(len(got) <= 1, f"{what}: it fell once ({got})")
    clear(session)
    return len(got)


def run(session):
    session.connect()
    host, guest = session.all
    expect_same_world(session.all, "near", timeout=10)
    trees, others = targets(host)
    print(f"    {len(trees)} trees {trees[:3]}, {len(others)} others {others[:3]}", flush=True)
    expect(len(trees) >= 6 and len(others) >= 4, "trees and others near the start")
    time.sleep(3)
    clear(session)

    # The host first; the farmhand has not heard of it.
    seen = 0
    for x, y, name in (trees[0], others[0]):
        guest.cmd({"cmd": "hold_world", "on": True})
        expect(host.cmd({"cmd": "fell", "x": x, "y": y})["fell"], f"the host broke the {name}")
        time.sleep(0.5)
        expect(guest.cmd({"cmd": "fell", "x": x, "y": y})["fell"], f"the farmhand broke the {name} too")
        time.sleep(1.5)
        guest.cmd({"cmd": "hold_world", "on": False})
        seen += once(session, name)

    # A sapling leaves no stump: only the message that it is gone tells the other.
    for g, other, (x, y, name) in ((host, guest, trees[4]), (guest, host, trees[5])):
        there = lambda who: who.cmd({"cmd": "object_at", "x": x, "y": y})["object"] == name
        expect(there(g) and there(other), f"the {name} is there for both")
        g.cmd({"cmd": "fell", "x": x, "y": y, "young": True})
        until(lambda: not there(g) and not there(other), f"the sapling {g.name} chopped to be gone for both", 15)
    clear(session)

    # Both within the same moment.
    both = 0
    for x, y, name in trees[1:4] + others[1:4]:
        fell = {}
        ts = [threading.Thread(target=lambda g=g: fell.update({g: g.cmd({"cmd": "fell", "x": x, "y": y})["fell"]})) for g in session.all]
        [t.start() for t in ts]
        [t.join() for t in ts]
        both += all(fell.values())
        seen += once(session, name)
    print(f"    {both} of 6 really broken by both, {seen} of 8 left something on the ground", flush=True)
    expect(seen >= 4, "things did fall")

    for g in session.all:
        expect(not g.state()["tick_errors"], f"no errors on {g.name}")
