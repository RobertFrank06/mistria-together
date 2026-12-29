"""The whole game with two players, in chapters that run side by side:
`tools/gametest.py run --tag full --jobs 6`. Nothing is walked or waited for: each chapter
jumps to its part with the game's own functions, the players take turns, and after each
step both games must agree. Scenes are skipped, so what happens inside one is not looked at."""
import time

from gametest import FARM_X, FARM_Y, Failure, expect, expect_same_world, settle, until
from gametest.scenarios._night import cal, finish_night, go_home
from gametest.scenarios._wallet import gold

TAGS = ("full",)


def st(g):
    return g.cmd({"cmd": "story_state"})


def free(games, timeout=40):
    """Skip and close whatever waits for the players, until all are free to play."""
    deadline = time.time() + timeout
    calm = 0
    while time.time() < deadline:
        busy = False
        for g in games:
            s = g.state()
            if st(g)["running"]:
                g.cmd({"cmd": "scene_skip"})
                busy = True
            elif g.cmd({"cmd": "textbox_next"})["open"]:
                busy = True
            elif s.get("paused") or s.get("traveling") or not s.get("in_world"):
                if s.get("paused"):
                    g.cmd({"cmd": "popup_close"})
                busy = True
        calm = 0 if busy else calm + 1
        if calm > 1:
            return
        time.sleep(0.15)
    raise Failure(f"still busy: {[(g.name, st(g)['running'], g.cmd({'cmd': 'ui_page'})) for g in games]}")


def same(games, what, timeout=15):
    """The story stands at the same point in both games."""
    def look(g):
        s = st(g)
        return {"quests": s["quests"], "seen": sorted(s["seen"]), "board": s["board"],
                "open": sorted(g.cmd({"cmd": "story_open"})["open"])}
    deadline = time.time() + timeout
    while True:
        a, b = (look(g) for g in games)
        if a == b:
            return
        if time.time() > deadline:
            diff = {}
            for k in a:
                if a[k] != b[k]:
                    diff[k] = ({q: (a[k].get(q), b[k].get(q)) for q in {*a[k], *b[k]} if a[k].get(q) != b[k].get(q)} if isinstance(a[k], dict)
                               else (sorted(set(a[k]) - set(b[k])), sorted(set(b[k]) - set(a[k]))))
            expect(False, f"{what}: the story is the same for both ({diff})")
        # One scene can bring on the next: a player may still be in it.
        free(games)


def play(games, scene):
    """The first of `games` comes to a scene; both see it."""
    games[0].cmd({"cmd": "scene_play", "id": scene})
    until(lambda: any(st(g)["running"] for g in games) or all(scene in st(g)["seen"] for g in games), f"{scene} to start", 15)
    deadline = time.time() + 40
    while not all(scene in st(g)["seen"] for g in games):
        if time.time() > deadline:
            raise Failure(f"{scene} did not play for both: {[(g.name, st(g)['running'], st(g)['due'], scene in st(g)['seen']) for g in games]}")
        for g in games:
            if st(g)["running"]:
                g.cmd({"cmd": "scene_skip"})
            else:
                g.cmd({"cmd": "textbox_next"})
                if g.state().get("paused"):
                    g.cmd({"cmd": "popup_close"})
        time.sleep(0.15)
    free(games)


def quest(games, name, scenes=(), done=None):
    """A quest from its start to its end, a scene (or None) before each stage is handed
    in, those left over after the last."""
    one = games[0]
    scenes = list(scenes)
    if name not in st(one)["quests"]:
        one.cmd({"cmd": "quest_start", "id": name})
    for _ in range(12):
        at = st(one)["quests"].get(name)
        until(lambda: st(games[1])["quests"].get(name) == at, f"{name} to stand at {at} for {games[1].name}", 15)
        if at == -1:
            break
        if scenes and scenes[0]:
            play(games, scenes[0])
        scenes = scenes[1:]
        if st(one)["quests"].get(name) == at:
            one.cmd({"cmd": "quest_next", "id": name})
            until(lambda: st(one)["quests"].get(name) != at, f"{name} to go on", 10)
        free(games)
    for scene in scenes:
        play(games, scene)
    expect(st(one)["quests"].get(name) == -1, f"{name} is done")


def chapter(session, steps):
    """`steps`: a scene ("name"), a scene of the night ("*name") or a quest (name, scenes...)."""
    session.connect()
    for g in session.all:
        g.cmd({"cmd": "story_on"})      # else no scene plays at night
    free(session.all)
    began = time.time()
    for i, step in enumerate(steps):
        games = session.all if i % 2 == 0 else session.all[::-1]
        t = time.time()
        if isinstance(step, tuple):
            quest(games, step[0], step[1:])
        elif step[0] == "*":
            night(session)
            expect(all(step[1:] in st(g)["seen"] for g in games), f"{step[1:]} played that night for both")
        else:
            play(games, step)
        same(games, str(step))
        print(f"    {time.time() - t:4.1f} s  {games[0].name}: {step}")
    for g in session.all:
        g.cmd({"cmd": "tp", "room": "farm", "x": 800, "y": 800})
        settle(g, 60)
    free(session.all)
    expect_same_world(session.all, "grid", timeout=15)
    print(f"    {len(steps)} steps in {time.time() - began:.0f} s")


def go(games, room, x, y, timeout=60):
    """All to a place; a scene that starts on the way may send them back first."""
    deadline = time.time() + timeout
    while True:
        for g in games:
            if g.state().get("room_name") != room:
                g.cmd({"cmd": "tp", "room": room, "x": x, "y": y, "aside": True})
        time.sleep(0.3)
        free(games, timeout)
        if all(g.state().get("room_name") == room for g in games):
            return
        if time.time() > deadline:
            raise Failure(f"not in {room}: {[(g.name, g.state().get('room_name')) for g in games]}")


def night(session, day=None):
    """Both to bed on `day` (0 = Spring 1), up the next morning."""
    if day is not None:
        for g in session.all:
            g.cmd({"cmd": "calendar", "day": day})
        until(lambda: cal(session.host) == cal(session.guests[0]) == day * 86400, f"day {day} for both", 15)
        time.sleep(1.2)
    go_home(session.all)
    free(session.all)
    c0 = cal(session.host)
    for g in session.all:
        g.cmd({"cmd": "bed", "action": "sleep"})

    def skip(g):
        if g.state().get("in_world") and st(g)["running"] not in ("", "sleep", "mt_sleep"):
            g.cmd({"cmd": "scene_skip"})
    finish_night(session.all, c0, 90, also=skip)
    free(session.all, 90)
    expect(cal(session.host) == cal(session.guests[0]) == c0 + 86400, f"day {c0 // 86400 + 1} for both")


def seasons(session, nights):
    """Real nights from the evenings in `nights` (0 = Spring 1, 28 days a season), with a crop of that season."""
    session.host.cmd({"cmd": "animal_add"})
    session.connect()
    free(session.all)
    for day, crop in nights:
        go(session.all, "farm", FARM_X, FARM_Y)
        for i, g in enumerate(session.all):
            x, y = int(FARM_X // 8) // 2 * 2 + 4 + 4 * i, int(FARM_Y // 8) // 2 * 2 + 6
            if crop:
                g.cmd({"cmd": "clear_field", "x": x, "y": y, "x1": x + 1, "y1": y + 1})
                g.cmd({"cmd": "till", "x": x, "y": y})
                g.cmd({"cmd": "plant", "x": x, "y": y, "crop": crop})
                g.cmd({"cmd": "water", "x": x, "y": y})
            g.cmd({"cmd": "bin_put", "count": 2})
        night(session, day)
        for room, x, y in (("farm", FARM_X, FARM_Y), ("town", 1000, 1300), ("farm", FARM_X, FARM_Y)):
            go(session.all, room, x, y)
        expect_same_world(session.all, "grid", timeout=15)
        same(session.all, f"day {day + 1}")
        host, guest = session.all
        facts = [(g.cmd({"cmd": "weather_now"})["w"], g.cmd({"cmd": "calendar"}), gold(g)) for g in (host, guest)]
        expect(facts[0] == facts[1], f"day {cal(host) // 86400}: weather, date and gold ({facts})")
