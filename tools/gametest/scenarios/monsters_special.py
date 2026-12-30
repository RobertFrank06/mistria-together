"""The monsters that are more than one body on a shared mine floor (MtMonsters.gml):
one that splits, the rock stack, the mimic; and what a monster throws is seen by
the player it is not thrown at."""
import time

from gametest import Failure, expect, expect_equal, settle, until
from gametest.scenarios._mines import enter

NAME = "monsters_special"
TAGS = ("mines",)
PLAYERS = 2
FPS = 60     # a spirit's picture keeps real time: at a faster game it winds up too long, and the game crashes
SETUP = "farm"


def monsters(g, **kw):
    return {m["i"]: m for m in g.cmd({"cmd": "monsters", **kw})["l"]}


def only(session, kind, dx=48):
    """The floor with one monster of this kind, near the host."""
    at = session.host.cmd({"cmd": "lying"})
    for _ in range(2):   # the second time without what the other game was still telling
        for g in session.all:
            g.cmd({"cmd": "monster_only"})
        time.sleep(0.5)
    # On the side of the host where there is floor.
    for sx, sy in ((dx, 0), (-dx, 0), (0, dx), (0, -dx), (dx // 2, 0), (-dx // 2, 0)):
        on_ground = []
        for g in session.all:
            g.cmd({"cmd": "arena", "heal": True})
            on_ground.append(g.cmd({"cmd": "monster_only", "kind": kind, "x": at["x"] + sx, "y": at["y"] + sy})["ground"])
        if all(on_ground):
            return
    raise Failure(f"no floor beside the host for a {kind}")


def same(session, what, n=None, timeout=10):
    host, guest = session.all

    def agree():
        a, b = monsters(host), monsters(guest)
        return a and set(a) == set(b) and (n is None or len(a) == n) and all(
            a[i]["ow"] == b[i]["ow"] >= 0 and a[i]["rest"] != b[i]["rest"]
            and abs(a[i]["x"] - b[i]["x"]) + abs(a[i]["y"] - b[i]["y"]) < 24 for i in a)
    until(agree, what, timeout)


def play_on(g):
    """Close the window the game shows for a new kind of item."""
    if g.state()["paused"]:
        g.cmd({"cmd": "popup_close"})
    return True


def run(session):
    session.connect()
    host, guest = session.all
    enter(session, [2, 2])
    for g in session.all:
        settle(g, 30)
    me = {g: g.cmd({"cmd": "monsters"})["me"] for g in session.all}

    # A sapling that splits: its children are there for both, and die for both.
    only(session, "sapling_orange")
    same(session, "one sapling, kept by one player", 1)
    keeper = host if monsters(host)[0]["ow"] == me[host] else guest
    other = guest if keeper is host else host
    keeper.cmd({"cmd": "monsters", "hit": 0, "d": 9999})
    until(lambda: len(monsters(keeper)) == 2, "the sapling to split", 15)
    same(session, "both children in both games", 2)
    child = sorted(monsters(other))[0]
    other.cmd({"cmd": "monsters", "hit": child, "d": 9999})
    until(lambda: child not in monsters(other) and child not in monsters(keeper), "a child to be dead in both games", 15)
    expect_equal(len(monsters(keeper)), 1, "the other child lives")

    # A player in a menu does not stop the monsters for the other one.
    time.sleep(1)
    for g in session.all:
        play_on(g)
    only(session, "sapling_orange")
    same(session, "a new sapling, kept by one player", 1)
    keeper = host if monsters(host)[0]["ow"] == me[host] else guest
    other = guest if keeper is host else host
    keeper.cmd({"cmd": "ui_open", "page": "journal"})
    keeper.wait(lambda s: s["paused"], "the keeper in a menu", 10)
    until(lambda: play_on(other) and monsters(other)[0]["ow"] == me[other] and not monsters(other)[0]["rest"], "the other player's game to take the monster", 5)
    keeper.cmd({"cmd": "ui_escape"})
    keeper.wait(lambda s: not s["paused"], "the menu closed", 10)
    same(session, "one keeper again", 1)
    other.cmd({"cmd": "monsters", "hit": 0, "d": 9999})
    until(lambda: 0 not in monsters(host) and 0 not in monsters(guest), "it to die like any other", 15)

    # The rock stack: two stones, one keeper, also after a blow.
    only(session, "rock_stack")
    same(session, "the rock stack in both games", 2)
    until(lambda: any(m["z"] < -60 for m in monsters(host).values()), "a stone to fly up", 30)
    until(lambda: any(m["z"] < -60 for m in monsters(guest).values()), "and in the other game", 5)
    a = monsters(host)
    hitter = guest if a[0]["ow"] == me[host] else host
    hitter.cmd({"cmd": "monsters", "hit": 0, "d": 1})
    until(lambda: all(m["ow"] == me[hitter] for g in session.all for m in monsters(g).values()), "both stones to be the hitter's", 5)
    same(session, "the stack to go on in both games", 2, 20)
    for i in (0, 1):
        if i in monsters(hitter):
            hitter.cmd({"cmd": "monsters", "hit": i, "d": 9999})
    until(lambda: not monsters(host) and not monsters(guest), "both stones to be gone in both games", 15)

    # The mimic: opened by one player, it wakes for both and is gone for both.
    only(session, "mimic")
    same(session, "the mimic in both games", 1)
    opener = guest if monsters(host)[0]["ow"] == me[host] else host
    watcher = host if opener is guest else guest
    chest = monsters(watcher)[0]["spr"]
    opener.cmd({"cmd": "monsters", "state": 0, "n": 1})
    until(lambda: monsters(opener).get(0, {}).get("ow") == me[opener], "the mimic to be the opener's", 5)
    until(lambda: play_on(opener) and "attack" in monsters(watcher).get(0, {"spr": ""})["spr"], f"the other player to see it wake ({chest})", 5, step=0.05)
    until(lambda: play_on(opener) and not monsters(host) and not monsters(guest), "it to be gone in both games", 20)

    # A flame spirit throws at one player; the other sees it.
    seen = {g: False for g in session.all}

    def thrown():
        for g in session.all:
            t = g.cmd({"cmd": "thrown"})
            seen[g] = seen[g] or (t["own"] == 0 and t["seen"] > 0)
        return any(seen.values())
    for dx in (70, -70, 45, -45):   # where it does not see a player it only stands about
        only(session, "spirit", dx)
        end = time.monotonic() + 15
        while time.monotonic() < end and not thrown():
            time.sleep(0.1)
        if any(seen.values()):
            break
    expect(any(seen.values()), "a player saw what was thrown at the other")
    for g in session.all:
        g.cmd({"cmd": "arena", "heal": True})
        g.cmd({"cmd": "monster_only", "kind": "mimic", "x": 0, "y": 0})
    until(lambda: all(g.cmd({"cmd": "thrown"})["seen"] == 0 for g in session.all), "nothing thrown to be left over", 20)
    time.sleep(1)
    for g in session.all:
        expect(not g.state()["tick_errors"], f"no errors on {g.name}")
        expect("monsters together:" not in g.log(), f"no warnings on {g.name}")
