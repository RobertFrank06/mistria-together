"""The four things a seal asks for may come from two players: what one offers lies there
for the other, a newcomer finds it, and the seal breaks for both, also when the two last
things are offered in the same moment."""
import threading
import time

from gametest import Failure, expect, expect_equal, until

NAME = "seal_offered_together"
TAGS = ("progress", "items")
PLAYERS = 2
SETUP = "farm"
WATER = ("lantern_moth", "ore_ruby", "stone_loach", "upper_mines_mushroom")
EARTH = ("coral_mantis", "ore_sapphire", "archerfish", "cave_kelp")


def at(g, seal):
    return g.cmd({"cmd": "seal"})[seal]


def go(session, room, floor):
    for g in session.all:
        g.cmd({"cmd": "mine", "floor": floor})

    def there():
        ok = True
        for g in session.all:
            if g.cmd({"cmd": "story_state"})["running"]:    # what plays on the first visit
                g.cmd({"cmd": "scene_skip"})
                ok = False
            s = g.state()
            if s["paused"]:
                g.cmd({"cmd": "popup_close"})
            ok = ok and s.get("room_name") == room and not s["paused"] and not s.get("traveling")
        return ok

    until(there, f"both at the {room}", 90)
    time.sleep(3)
    until(there, f"both free at the {room}", 60)


def quest(g, q):
    m = g.cmd({"cmd": "story_state"})["quests"]
    return m.get(q)


def broken(session, q, scene):
    """The scene plays for both and the quest is done."""
    seen = set()

    def step():
        for g in session.all:
            if g.cmd({"cmd": "story_state"})["running"] == scene:
                seen.add(g.name)
                g.cmd({"cmd": "scene_skip"})
            if g.state()["paused"]:
                g.cmd({"cmd": "popup_close"})
        return len(seen) == 2 and all(quest(g, q) == -1 for g in session.all)

    try:
        until(step, f"{scene} for both and {q} done", 60)
    except Failure:
        print(f"    {scene} seen by {seen}, quest {[quest(g, q) for g in session.all]}")
        raise


def run(session):
    session.host.cmd({"cmd": "seal", "seal": "water", "lay": {WATER[0]: 1}})
    session.connect()
    host, guest = session.all
    until(lambda: at(guest, "water") == {WATER[0]: 1}, "the newcomer to find what lies there", 10)
    go(session, "water_seal", 19)
    host.cmd({"cmd": "quest_start", "id": "the_water_tablet", "stage": 1})
    until(lambda: quest(guest, "the_water_tablet") == 1, "the quest for both", 10)
    guest.cmd({"cmd": "seal", "offer": {WATER[1]: 1}})
    until(lambda: at(host, "water") == {WATER[0]: 1, WATER[1]: 1}, "the host to see the farmhand's offering", 10)
    host.cmd({"cmd": "seal", "offer": {WATER[2]: 1}})
    until(lambda: len(at(guest, "water")) == 3, "the farmhand to see the host's", 10)
    guest.cmd({"cmd": "seal", "menu": {WATER[3]: 1}})
    until(lambda: guest.cmd({"cmd": "shop_menu"})["storage"], "the farmhand to have the tablet open", 5)
    host.cmd({"cmd": "seal", "offer": {WATER[3]: 1}})
    until(lambda: not guest.cmd({"cmd": "shop_menu"})["storage"], "it closes: the seal has everything", 10)
    broken(session, "the_water_tablet", "break_water_seal")

    # The two last things at once, and one thing twice.
    host.cmd({"cmd": "quest_start", "id": "the_earth_tablet", "stage": 1})
    until(lambda: quest(guest, "the_earth_tablet") == 1, "the next quest for both", 15)
    time.sleep(2)
    go(session, "earth_seal", 39)
    for g in session.all:
        g.cmd({"cmd": "items_clear"})
    gives = {host: (EARTH[0], EARTH[1]), guest: (EARTH[0], EARTH[2], EARTH[3])}
    ts = [threading.Thread(target=lambda g=g: g.cmd({"cmd": "seal", "offer": {i: 1 for i in gives[g]}})) for g in session.all]
    for t in ts:
        t.start()
    for t in ts:
        t.join()
    broken(session, "the_earth_tablet", "break_earth_seal")
    expect_equal((at(host, "earth"), at(guest, "earth")), ({i: 1 for i in EARTH},) * 2, "one of each lies there")
    back = sum(g.cmd({"cmd": "bag_count", "item": EARTH[0]})["n"] for g in session.all)
    lying = [i for i in guest.cmd({"cmd": "items_near"})["items"] if i["item"] == EARTH[0]]
    expect(back + len(lying) == 1, f"the one too many came back (bags {back}, ground {lying})")
    for g in session.all:
        expect(not g.state()["tick_errors"], f"no errors on {g.name}")
