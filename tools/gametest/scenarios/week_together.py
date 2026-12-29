"""Seven days in a row on one farm. Both players work at random with the game's own keys
(tools, seeds, trees, the bag, the mines, the town, the animals, the shipping bin), and
every evening and morning both games are compared. Run by name; MT_WEEK_SEED picks another week,
MT_WEEK_DAYS another length."""
import os
import random
import re
import time

from gametest import Failure, expect, expect_same_world, settle, until
from gametest.scenarios._night import cal, finish_night, go_home
from gametest.scenarios._wallet import gold

NAME = "week_together"
TAGS = ("sync", "night")
PLAYERS = 2
SETUP = "farm"
MANUAL = True
TOOLS = ("hoe_gold", "axe_gold", "pick_axe_gold", "watering_can_gold", "shovel_gold", "net_gold", "sword_gold")
WALK = ("Up", "Down", "Left", "Right")


def free(g):
    """Out of whatever waits for the player: scenes, windows, textboxes."""
    for _ in range(80):
        s = g.cmd({"cmd": "story_state"})
        if s["running"]:
            g.cmd({"cmd": "scene_skip"})
        elif g.cmd({"cmd": "textbox_next"})["open"]:
            pass
        elif g.state()["paused"]:
            g.cmd({"cmd": "popup_close"})
        else:
            return
        time.sleep(0.25)
    raise Failure(f"{g.name} is stuck: {g.cmd({'cmd': 'ui_page'})}, paused {g.state()['paused']}")


LOG = []    # what was done to the soil, and who went where


def note(g, what):
    LOG.append(f"{time.monotonic():.2f} {g.name} {what}")


def to(g, room, x, y):
    note(g, f"goes to {room}")
    g.cmd({"cmd": "tp", "room": room, "x": x, "y": y, "aside": True})
    g.wait(lambda s: s.get("room_name") == room, f"{g.name} in {room}", 60)
    settle(g, 60)
    free(g)


def work(rng, g, n):
    """Some tool, some steps, some swings."""
    for _ in range(n):
        g.cmd({"cmd": "give", "item": rng.choice(TOOLS), "hold": True})
        g.cmd({"cmd": "key", "key": rng.choice(WALK), "frames": rng.randint(5, 50)})
        time.sleep(0.7)
        for _ in range(rng.randint(1, 3)):
            g.cmd({"cmd": "key", "key": "UseToolCharged", "frames": rng.choice((3, 3, 40))})
            time.sleep(0.9)
        free(g)


def plant(rng, g):
    s = g.state()
    if s["room_name"] != "farm":
        return
    x, y = int(s["x"] // 8) + rng.randint(-6, 6), int(s["y"] // 8) + rng.randint(-6, 6)
    x, y = x // 2 * 2, y // 2 * 2
    done = [g.cmd({"cmd": c, "x": x, "y": y}) for c in ("till", "plant", "water")]
    note(g, f"plants @{x},{y} from {s['x'] / 8:.0f},{s['y'] / 8:.0f}: {[list(d.values()) for d in done]}")


def fell(rng, g):
    """The nearest-by tree, stump or rock out of eight tries."""
    s = g.state()
    if s["room_name"] != "farm":
        return
    x, y = s["x"] / 8, s["y"] / 8
    near = [r for r in g.cmd({"cmd": "roots_here"})["roots"] if abs(r[0] - x) + abs(r[1] - y) < 40]
    for r in rng.sample(near, min(8, len(near))):
        name = g.cmd({"cmd": "object_at", "x": r[0], "y": r[1]})["object"]
        if any(k in name for k in ("tree", "oak", "maple", "pine", "stump", "rock", "stone", "branch")):
            g.cmd({"cmd": "fell", "x": r[0], "y": r[1]})
            time.sleep(0.8)
            free(g)
            return


def hand_over(rng, g):
    g.cmd({"cmd": "give", "item": rng.choice(("potato", "bread", "ore_stone")), "count": rng.randint(1, 4), "hold": True})
    g.cmd({"cmd": "key", "key": "Throw", "frames": 3})
    time.sleep(0.8)
    free(g)


def pick_up(rng, g):
    g.cmd({"cmd": "pickup_nearest"})
    time.sleep(0.5)
    free(g)


def day(rng, session, d):
    host, guest = session.all
    spots = [(800, 800), (700, 900), (900, 700), (640, 760)]
    for g in session.all:
        to(g, "farm", *rng.choice(spots))
        g.cmd({"cmd": "arena", "heal": True})
    trip = rng.choice(("town", "mines", "beach", "farm"))
    for step in range(6):
        for g in rng.sample(session.all, 2):
            rng.choice((lambda: work(rng, g, 2), lambda: work(rng, g, 1), lambda: plant(rng, g), lambda: fell(rng, g),
                        lambda: hand_over(rng, g), lambda: pick_up(rng, g), lambda: g.cmd({"cmd": "bin_put", "count": rng.randint(1, 5)})
                        if g.state()["room_name"] == "farm" else None))()
        if step == 2 and trip != "farm":
            who = rng.choice((session.all, [host], [guest]))
            print(f"    day {d}: {[g.name for g in who]} to the {trip}")
            for g in who:
                if trip == "mines":
                    g.cmd({"cmd": "mine", "floor": rng.randint(1, 6)})
                    g.wait(lambda s: str(s.get("loc", "")).startswith("dng:"), f"{g.name} in the mines", 60)
                    settle(g, 60)
                    free(g)
                    g.cmd({"cmd": "arena", "heal": True})
                else:
                    to(g, trip, *((1000, 1300) if trip == "town" else (400, 400)))
    for g in session.all:
        g.cmd({"cmd": "popup_close"})
        if g.state()["room_name"] != "farm":
            to(g, "farm", 800, 800)


def facts(g):
    return {
        "calendar": cal(g),
        "gold": gold(g),
        "quests": g.cmd({"cmd": "story_state"})["quests"],
        "animals": [(a["idx"] if "idx" in a else a.get("i"), a.get("hp")) for a in g.cmd({"cmd": "animals"})["animals"]],
        "ground": sorted((i["gid"], i["item"]) for i in g.cmd({"cmd": "items_near"})["items"]),
        "bin": g.cmd({"cmd": "bin_value"})["value"],
        "weather": g.cmd({"cmd": "weather_now"})["w"],
        "schedules": g.cmd({"cmd": "villagers"})["sched"],
    }


def around(session):
    """What each game has beside the first cells that differ."""
    a, b = (set(g.cmd({"cmd": "digest", "scope": "grid"})["lines"]) for g in session.all)
    for line in sorted(a ^ b)[:4]:
        x, y = (int(v) for v in re.search(r"@(\d+),(\d+)", line).groups())
        for g, lines in zip(session.all, (a, b)):
            near = []
            for other in lines:
                m = re.search(r"@(\d+),(\d+)", other)
                if m and abs(int(m[1]) - x) < 7 and abs(int(m[2]) - y) < 7:
                    near.append(other)
            print(f"    {g.name} near {line}: {sorted(near)}, player at {g.state()['x'] / 8:.0f},{g.state()['y'] / 8:.0f}")
    print("    " + "\n    ".join(LOG[-60:]))


def compare(session, when):
    for g in session.all:
        if g.state()["room_name"] != "farm":
            to(g, "farm", 800, 800)
        free(g)
    a = b = None
    for _ in range(24):
        a, b = (facts(g) for g in session.all)
        if a == b:
            break
        time.sleep(0.5)
    diff = {k: (a[k], b[k]) for k in a if a[k] != b[k]}
    if "schedules" in diff:
        x, y = diff["schedules"]
        diff["schedules"] = {k: (x[k], y.get(k)) for k in x if x[k] != y.get(k)}
    expect(not diff, f"{when}: both games agree ({str(diff)[:900]})")
    try:
        expect_same_world(session.all, "grid", timeout=10)
    except Failure:
        around(session)
        raise
    for g in session.all:
        expect(not g.state()["tick_errors"], f"{when}: no errors on {g.name} ({g.state()['tick_errors']})")


def run(session, seed=None):
    seed = seed or int(os.environ.get("MT_WEEK_SEED", "1"))
    rng = random.Random(seed)
    session.host.cmd({"cmd": "animal_add"})
    session.connect()
    for d in range(int(os.environ.get("MT_WEEK_DAYS", "7"))):
        print(f"    --- day {d} (seed {seed}), {cal(session.host)}")
        day(rng, session, d)
        compare(session, f"day {d}, evening")
        c0 = cal(session.host)
        go_home(session.all)
        for g in session.all:
            free(g)
            g.cmd({"cmd": "bed", "action": "sleep"})
        finish_night(session.all, c0, 200)
        for g in session.all:
            settle(g, 60)
            free(g)
        compare(session, f"day {d + 1}, morning")
