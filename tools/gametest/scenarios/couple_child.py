"""Two players who are married (MtCouple.gml) kiss and have a child: asked for in
the panel, named by one of them, carried on the back for the other to see. A night
passes with it, and it is kept with the farm."""
import json
import os
import time

from gametest import game_screenshot, expect, expect_equal, settle, teleport, until
from gametest.scenarios._couple import C, answer, beside, sleep_all
from gametest.scenarios._night import finish_night

NAME = "couple_child"
TAGS = ("night", "progress")
PLAYERS = 2
SETUP = "farm"
SHOTS = os.environ.get("MT_WEDDING_SHOTS")     # a folder for a picture


def run(session):
    session.connect()
    host, guest = session.host, session.guests[0]
    host.cmd({**C, "married": True})
    until(lambda: guest.cmd(C)["line"] == "Married to P1", "the farmhand to know", 10)
    beside(host, guest)
    until(lambda: guest.cmd({**C, "press": True})["found"], "the button to kiss", 10)
    settle(guest)
    settle(host)
    host.cmd({"cmd": "ui_open", "page": "panel"})
    host.cmd({"cmd": "ui_tap", "label": "Married to"})
    answer(host, "couple", "Have a child")
    answer(guest, "child", "Yes!")
    until(lambda: host.cmd(C)["list"][0]["due"] > 0, "the child to be on its way", 10)
    settle(guest)
    settle(host)
    host.cmd({**C, "day": True})
    finish_night(session.all, sleep_all(session))
    until(lambda: guest.cmd(C)["naming"], "the farmhand to be asked for a name", 60)
    guest.cmd({**C, "name": True})
    until(lambda: len(guest.cmd(C)["kids"]) == 1, "the child to be with the farmhand", 15)
    beside(host, guest)
    until(lambda: any(b.startswith("baby_back_") for b in host.cmd(C)["backs"]), "the host to see it on the farmhand's back", 15)
    if SHOTS:
        teleport([guest], "farm", 965, 700)     # out from behind the tree
        settle(guest)
        guest.cmd({**C, "turn": True})
        time.sleep(1)
        game_screenshot(host, f"{SHOTS}/child.png")
    expect_equal(host.cmd(C)["kids"], [], "and not to carry it too")

    # The game's own children need a spouse of the town: a night must pass without an error.
    finish_night(session.all, sleep_all(session))
    for g in session.all:
        settle(g, 60)
        expect_equal(g.state()["tick_errors"], {}, f"no errors on {g.name}")
    until(lambda: len(guest.cmd(C)["kids"]) == 1, "the child in the morning", 20)
    host.cmd({"cmd": "save"})
    ident = host.cmd({"cmd": "save_info"})["ident"]
    tag = json.loads((host.data / "mod_data" / "mistria_together" / "saves" / f"{ident}.json").read_text())
    found = json.dumps(tag)
    expect('"couples"' in found and guest.cmd(C)["kids"][0]["n"] in found, "the couple and the child are saved with the farm")

    # Ending it is asked first, and takes the child along.
    for label in ("No", "Yes, end it"):
        settle(guest)
        guest.cmd({"cmd": "ui_open", "page": "panel"})
        guest.cmd({"cmd": "ui_tap", "label": "Married to"})
        answer(guest, "couple", "End it")
        answer(guest, "couple_end", label)
        if label == "No":
            time.sleep(1)
            expect(len(host.cmd(C)["list"]) == 1 and len(guest.cmd(C)["kids"]) == 1, "a no changes nothing")
    for g in session.all:
        until(lambda: g.cmd(C)["list"] == [] and g.cmd(C)["kids"] == [], f"it to be over on {g.name}", 10)
