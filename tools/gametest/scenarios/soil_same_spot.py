"""Both players hoe, plant, water and dig on the same few cells at the same time, now and
then one of them walking in or out: afterwards both farms have the same soil."""
import random
import threading
import time

from gametest import expect_same_world, settle

NAME = "soil_same_spot"
TAGS = ("sync",)
PLAYERS = 2
SETUP = "farm"
ROUNDS = 12


def run(session):
    session.connect()
    s = session.host.state()
    x, y = int(s["x"] // 8) // 2 * 2 + 4, int(s["y"] // 8) // 2 * 2
    cells = [(x + 2 * i, y + 2 * j) for i in range(3) for j in range(2)]

    def work(g, seed, away):
        rng = random.Random(seed)
        for n in range(14):
            cx, cy = rng.choice(cells)
            what = rng.choice(("plant", "till", "water", "water", "shovel"))
            if away and n == 7:
                g.cmd({"cmd": "tp", "room": "player_home", "x": 200, "y": 200})
                g.wait(lambda t: t.get("room_name") == "player_home", "in the house", 40)
                g.cmd({"cmd": "tp", "room": "farm", "x": s["x"], "y": s["y"]})
                g.wait(lambda t: t.get("room_name") == "farm", "back", 40)
            if what == "plant":
                for c in ("till", "plant", "water"):
                    g.cmd({"cmd": c, "x": cx, "y": cy})
            else:
                g.cmd({"cmd": what, "x": cx, "y": cy})
            time.sleep(rng.choice((0, 0, 0.05, 0.3)))

    for r in range(ROUNDS):
        ts = [threading.Thread(target=work, args=(g, r * 10 + i, r % 4 == 1 + i)) for i, g in enumerate(session.all)]
        for t in ts:
            t.start()
        for t in ts:
            t.join()
        for g in session.all:
            settle(g)
        print(f"    round {r}")
        expect_same_world(session.all, "near", timeout=6)
