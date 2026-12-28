"""Animals walk the same way in every game: one player's game moves them, the others
follow (`am`, MtRanch.gml). It goes on when that player is in a menu or leaves, and an
animal somebody carries is not also on the ground."""
import math
import time

from gametest import expect, until
from gametest.scenarios.animal_products import night

NAME = "animals_same_spot"
TAGS = ("animals", "sync")
PLAYERS = 2
SETUP = "farm"


def run(session):
    session.connect()
    host, guest = session.host, session.guests[0]
    host.cmd({"cmd": "animal_add"})
    host.cmd({"cmd": "animal_rooster"})
    night(session)
    dyn = host.cmd({"cmd": "coops"})["dyns"][0]

    def enter(g):
        g.cmd({"cmd": "tp", "room": "small_coop", "dyn": dyn, "x": 100, "y": 100})
        g.wait(lambda s: s.get("room_name") == "small_coop" and not s.get("traveling"), f"{g.name} in the coop", 40)

    def where(g):
        return g.cmd({"cmd": "animals_drawn"})

    def watch(seconds, what):
        near = far = 0
        walked = {}
        for _ in range(int(seconds * 4)):
            time.sleep(0.25)
            a, b = where(host), where(guest)
            for i in set(a) & set(b):
                near += math.dist(a[i][:2], b[i][:2]) <= 8
                far += math.dist(a[i][:2], b[i][:2]) > 8
                walked.setdefault(i, set()).add((round(a[i][0]), round(a[i][1])))
        print(f"    {what}: together {near}, apart {far}, spots {[len(w) for w in walked.values()]}", flush=True)
        expect(near >= seconds * 4 and far <= near * 0.05, f"{what}: the animals are in the same places")
        if seconds >= 12:    # in a short while both may just stand
            expect(sum(len(w) for w in walked.values()) > 4, f"{what}: they walk about")

    enter(guest)
    time.sleep(4)
    enter(host)
    time.sleep(3)
    watch(15, "the farmhand came first")
    guest.cmd({"cmd": "menu_open"})
    time.sleep(3)
    watch(12, "the farmhand in a menu")
    guest.cmd({"cmd": "menu_close"})
    time.sleep(3)
    watch(8, "both again")

    # Carried: only in the arms, and put down in the same spot.
    for by, other in ((guest, host), (host, guest)):
        idx = str(int(by.cmd({"cmd": "animal_hold"})["idx"]))
        until(lambda: where(other)[idx][0] < 0, "the carried animal gone from the ground", 10)
        time.sleep(4)
        expect(where(other)[idx][0] < 0, "still in the arms")
        by.cmd({"cmd": "animal_put"})
        until(lambda: where(other)[idx][0] > 0, "it stands again", 10)
        time.sleep(2)
        watch(6, f"put down by {by.name}")
    guest.cmd({"cmd": "tp", "room": "player_home", "x": 200, "y": 200})
    guest.wait(lambda s: s.get("room_name") == "player_home", "the farmhand gone", 40)
    time.sleep(3)
    a = where(host)
    time.sleep(12)
    expect(any(where(host)[i][:2] != a[i][:2] for i in a), "alone, the animals still walk")
    for g in session.all:
        expect(not g.state()["tick_errors"], f"no errors on {g.name}")
