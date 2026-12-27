"""Two players marry as one marries somebody of the town (MtCouple.gml): a
proposal with a flower, the calendar, and the wedding played by both games with the other
player in it."""
import os
import time

from gametest import game_screenshot, expect, expect_equal, settle, until
from gametest.scenarios._couple import C, answer, beside, sleep_all
from gametest.scenarios._night import cal

NAME = "marry_player"
TAGS = ("night", "progress", "scene")
PLAYERS = 2
SETUP = "farm"
SHOTS = os.environ.get("MT_WEDDING_SHOTS")     # a folder for pictures of the scene


def run(session):
    session.connect()
    host, guest = session.host, session.guests[0]
    beside(host, guest)
    guest.cmd({"cmd": "give", "item": "tulip", "count": 1, "hold": True})
    for word in ("No", "Yes!"):
        until(lambda: guest.cmd({**C, "press": True})["can"], "the button to propose", 15)
        answer(host, "proposal", word)
        settle(guest)
        settle(host)
        if word == "No":
            expect_equal(host.cmd(C)["list"], [], "a no is a no")
    for g in session.all:
        until(lambda: len(g.cmd(C)["list"]) == 1 and g.cmd(C)["list"][0]["d"] > 0, f"{g.name} to know the wedding day", 15)
    print(f"    {host.cmd(C)['line']} / {guest.cmd(C)['line']}")
    expect(guest.cmd(C)["held"] != "tulip", "the flower is given away")
    expect_equal(guest.cmd({"cmd": "wedding_info"})["date"], host.cmd(C)["list"][0]["d"], "the day is in the farmhand's calendar")
    expect(guest.cmd({**C, "close": True})["calendar"], "the one who proposed picks the day in the calendar")
    settle(guest)

    # The wedding, tomorrow. Both games play it.
    host.cmd({**C, "day": True})
    c0 = sleep_all(session)
    seen = {g.name: set() for g in session.all}
    shots = 0
    deadline = time.time() + 170
    while time.time() < deadline and not all(cal(g) == c0 + 2 * 86400 and not g.cmd(C)["scene"] for g in session.all):
        for g in session.all:
            s = g.cmd(C)
            if s["scene"]:
                seen[g.name].add(s["scene"])
            if s["partner"]:
                seen[g.name].add("partner")
                shots += 1
                if SHOTS and shots % 6 == 0:
                    game_screenshot(g, f"{SHOTS}/wedding_{shots:03}_{g.name}.png")
            g.cmd({"cmd": "summary_next"})
            g.cmd({"cmd": "outfit_ok"})
            g.cmd({"cmd": "textbox_next"})
        time.sleep(0.2)
    print(f"    {seen}")
    for g in session.all:
        expect("mt_wedding" in seen[g.name] and "wedding" not in seen[g.name], f"{g.name} plays the players' wedding")
        expect("partner" in seen[g.name], f"{g.name} sees the other one in it")
        expect(cal(g) == c0 + 2 * 86400, f"{g.name} is in the day after")
        settle(g, 60)
        expect("Married to " in g.cmd(C)["line"], g.cmd(C)["line"])
    expect(host.cmd({"cmd": "children"})["spouse"] == "", "nobody of the town is married by mistake")
