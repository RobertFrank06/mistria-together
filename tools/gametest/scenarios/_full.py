"""The whole game with two players, in chapters that run side by side:
`tools/gametest.py run --rush`. Nothing is walked or waited for: each chapter
jumps to its part with the game's own functions, the players take turns, and after each
step both games must agree. Scenes are skipped, so what happens inside one is not looked at."""
import importlib
import time

from gametest import (FARM_ROOM, FARM_X, FARM_Y, FPS, LOOK, Failure, SharedSession, Skip, expect, expect_no_tick_errors,
                      expect_same_world, until, wait_arrived)
from gametest.scenarios._night import NIGHT, cal, finish_night, go_home
from gametest.scenarios._wallet import gold

TAGS = ("full",)


def st(g):
    return g.cmd({"cmd": "story_state"})


def free(games, timeout=40, quiet=0.25):
    """Skip and close whatever waits for the players, until all are free to play."""
    deadline = time.time() + timeout
    calm = time.time()
    while time.time() < deadline:
        busy = False
        for g in games:
            s = g.state()
            if s.get("scene"):
                g.cmd({"cmd": "scene_skip"})
                busy = True
            elif s.get("text"):
                g.cmd({"cmd": "textbox_next"})
                busy = True
            elif s.get("paused") or s.get("traveling") or not s.get("in_world"):
                if s.get("paused"):
                    g.cmd({"cmd": "popup_close"})
                busy = True
        if busy:
            calm = time.time()
        elif time.time() - calm > quiet:     # the other game may only be about to follow
            return
        time.sleep(LOOK)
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
    until(lambda: any(g.state().get("scene") for g in games) or all(scene in st(g)["seen"] for g in games), f"{scene} to start", 15)
    deadline = time.time() + 40
    while True:
        waiting = [g.state() for g in games]
        if not any(s.get("scene") for s in waiting) and all(scene in st(g)["seen"] for g in games):
            break
        if time.time() > deadline:
            raise Failure(f"{scene} did not play for both: {[(g.name, st(g)['running'], st(g)['due'], scene in st(g)['seen']) for g in games]}")
        for g, s in zip(games, waiting):
            if s.get("scene"):
                g.cmd({"cmd": "scene_skip"})
            elif s.get("text"):
                g.cmd({"cmd": "textbox_next"})
            elif s.get("paused"):
                g.cmd({"cmd": "popup_close"})
        time.sleep(LOOK)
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
    go(session.all, "farm", FARM_X, FARM_Y)
    expect_same_world(session.all, "grid", timeout=15)
    print(f"    {len(steps)} steps in {time.time() - began:.0f} s")


def go(games, room, x, y, timeout=60):
    """All to a place; a scene that starts on the way may send them back first."""
    deadline = time.time() + timeout
    while True:
        for g in games:
            if g.state().get("room_name") != room:
                g.cmd({"cmd": "tp", "room": room, "x": x, "y": y, "aside": True})
        time.sleep(0.05)
        free(games, timeout)
        if all(g.state().get("room_name") == room for g in games):
            return
        if time.time() > deadline:
            raise Failure(f"not in {room}: {[(g.name, g.state().get('room_name')) for g in games]}")


def skip_night_scene(g):
    if g.state().get("scene") not in (None, "", "sleep", "mt_sleep"):
        g.cmd({"cmd": "scene_skip"})


def night(session, day=None):
    """Both to bed on `day` (0 = Spring 1), up the next morning."""
    if day is not None:
        for g in session.all:
            g.cmd({"cmd": "calendar", "day": day})
        until(lambda: cal(session.host) == cal(session.guests[0]) == day * 86400, f"day {day} for both", 15)
        time.sleep(0.5)
    go_home(session.all)
    free(session.all)
    c0 = cal(session.host)
    for g in session.all:
        g.cmd({"cmd": "bed", "action": "sleep"})
    finish_night(session.all, c0, 90, also=skip_night_scene)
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
        go(session.all, "farm", FARM_X, FARM_Y)
        expect_same_world(session.all, "grid", timeout=15)
        go(session.all, "town", 1000, 1300)
        same(session.all, f"day {day + 1}")
        host, guest = session.all
        facts = [(g.cmd({"cmd": "weather_now"})["w"], g.cmd({"cmd": "calendar"}), gold(g)) for g in (host, guest)]
        expect(facts[0] == facts[1], f"day {cal(host) // 86400}: weather, date and gold ({facts})")


def tidy(games):
    """Both players free, at the farm's spot with empty bags, in the morning."""
    for g in games:
        g.cmd({"cmd": "tidy"})
    free(games, 15)
    host = games[0]
    for g in games:
        g.log_offset = g.out.stat().st_size
        g.cmd({"cmd": "tp", "room": FARM_ROOM, "x": FARM_X, "y": FARM_Y}, timeout=45)
    for g in games:
        wait_arrived(g, 10)

    def clear():
        host.cmd({"cmd": "items_gone"})
        for g in games:
            g.cmd({"cmd": "items_clear"})
        return not any(g.cmd({"cmd": "items_near"})["items"] for g in games)
    until(clear, "the ground to be clear", 10, 0.2)
    for g in games:
        g.cmd({"cmd": "tidy"})      # what was picked up on the way
    if not 7 * 3600 < (host.state().get("clk") or 0) < 15 * 3600:
        host.cmd({"cmd": "clock", "set": 8 * 3600})


class Quicker:
    """`time` for scenarios whose games run faster than usual: a fixed wait is a third as
    long, which is still more time in the game than it was written for."""

    def __getattr__(self, name):
        return getattr(time, name)

    @staticmethod
    def sleep(seconds):
        time.sleep(max(seconds / 3, min(seconds, 0.4)))


def mechanics(session, names):
    """The scenarios `names`, one after the other on one farm, always in this order. One that
    fails does not stop the others, as long as both players can still play."""
    session.connect()
    tidy(session.all)
    failed = []
    for name in names:
        t = time.time()
        module = importlib.import_module(f"gametest.scenarios.{name}")
        clock = getattr(module, "time", None)
        try:
            NIGHT["also"] = skip_night_scene
            if clock and session.host.fps >= 4 * FPS:
                module.time = Quicker()
            module.run(SharedSession(session.all, True, session.hosting))
            expect_no_tick_errors(session.all)
            if name == names[-1] and not all(g.state().get("online") for g in session.all):
                break       # it ended the session on purpose, so nothing can come after it
            tidy(session.all)
            expect_same_world(session.all, "grid", timeout=6)
        except Skip as e:
            print(f"    SKIP {name}: {e}")
        except Exception as e:
            print(f"    FAILED in {name}: {type(e).__name__}: {e}")
            failed.append(name)
            try:
                tidy(session.all)
            except Exception as gone:
                raise Failure(f"no way on after {name}: {gone} (failed: {failed})")
        finally:
            NIGHT["also"] = None
            if clock:
                module.time = clock
        print(f"    {time.time() - t:4.1f} s  {name}")
    expect(not failed, f"every mechanic works ({failed})")
