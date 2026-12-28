"""Going to bed lies the character down for everyone to see, and two players in
one bed lie beside each other. Getting up puts them where they stood; in the
morning they wake up beside each other (MtCouple.gml)."""
import os
import time

from gametest import game_screenshot, expect, expect_equal, settle, until
from gametest.scenarios._night import cal, finish_night, go_home

NAME = "bed_shared"
TAGS = ("night",)
PLAYERS = 2
SETUP = "farm"
L = {"cmd": "lying"}
SHOTS = os.environ.get("MT_WEDDING_SHOTS")     # a folder for a picture


def run(session):
    session.connect()
    host, guest = session.host, session.guests[0]
    go_home(session.all)
    for g in session.all:
        settle(g)
    x0 = guest.cmd(L)["x"]
    guest.cmd({"cmd": "bed", "action": "sleep"})
    s = guest.cmd(L)
    expect(s["lying"] and s["asleep"], "the farmhand lies in bed")
    until(lambda: any(o["asleep"] and abs(o["x"] - s["x"]) < 2 for o in host.cmd(L)["others"]), "the host to see it lying there", 10)
    if SHOTS:
        time.sleep(0.5)
        game_screenshot(guest, f"{SHOTS}/bed_0.png")
        game_screenshot(host, f"{SHOTS}/bed_00.png")
    guest.cmd({"cmd": "bed", "action": "get_up"})
    until(lambda: not guest.cmd(L)["lying"], "the farmhand to get up", 5)
    expect(abs(guest.cmd(L)["x"] - x0) < 16 and not guest.cmd(L)["asleep"], "and stands where it stood")
    settle(guest)
    until(lambda: not any(o["asleep"] for o in host.cmd(L)["others"]), "the host to see it up again", 10)
    c0 = cal(host)
    guest.cmd({"cmd": "bed", "action": "sleep"})
    until(lambda: host.cmd({"cmd": "night_state"})["ready"], "the host to know the farmhand is in bed", 5)
    host.cmd({"cmd": "bed", "action": "sleep"})
    # The host lay down last: its night starts at once, and no "Waiting for
    # everyone" window may open after it (it stayed over the summary until morning).
    n = host.cmd({"cmd": "night_state"})
    expect(n["gate_open"] and n["popup_text"] == "", f"the last one in bed gets no waiting window ({n['popup_text']!r})")
    h, g = host.cmd(L), guest.cmd(L)
    print(f"    host at {h['x']}, {h['y']}; farmhand at {g['x']}, {g['y']}")
    expect(h["y"] == g["y"] and 10 <= abs(h["x"] - g["x"]) <= 24, "side by side in one bed")
    for a in session.all:
        until(lambda: any(o["asleep"] for o in a.cmd(L)["others"]), f"{a.name} to see the other one beside it", 3)
    apart = []
    for _ in range(12):
        h, g = host.cmd(L), guest.cmd(L)
        if h["lying"] and g["lying"]:
            apart.append(abs(h["x"] - g["x"]))
            expect(all(o["asleep"] and not o["hidden"] for o in h["others"] + g["others"]), f"each sees the other in it ({h} {g})")
            if SHOTS and len(apart) in (1, 4, 8):
                game_screenshot(host, f"{SHOTS}/bed_{len(apart)}.png")
    print(f"    apart while falling asleep: {apart}")
    expect(apart and min(apart) >= 10, "and they stay there while falling asleep")
    finish_night(session.all, c0)
    for g in session.all:
        settle(g, 60)
        expect_equal(g.state()["tick_errors"], {}, f"no errors on {g.name}")
        t0 = time.time()     # the game's own waking up takes a moment
        until(lambda: not g.cmd(L)["lying"] and not g.cmd(L)["asleep"], f"{g.name} is up", 8)
        print(f"    {g.name} got up {time.time() - t0:.1f} s after the world was there")
