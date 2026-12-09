"""The Spring (Spring 14) and Harvest (Fall 7) festivals are announced by a
scene that each game plays when its player walks onto the farm; it starts
the festival's gathering quest (a personal score, `quest_artifacts`). Both
players get the scene and the quest."""
import time

from gametest import expect

NAME = "festival_quests"
TAGS = ("progress", "scene")
PLAYERS = 2
SETUP = "farm"
FESTIVALS = ((13, "the_spring_festival"), (62, "the_harvest_festival"))


def run(session):
    session.connect()
    for day, quest in FESTIVALS:
        q = {"cmd": "quest", "id": quest}
        for g in session.all:
            g.cmd({"cmd": "calendar", "day": day})
            g.cmd({"cmd": "tp", "room": "player_home", "x": 200, "y": 200})
        time.sleep(6)
        for g in session.all:
            g.cmd({"cmd": "tp", "room": "farm", "x": 800, "y": 800})
        deadline = time.time() + 120
        while time.time() < deadline:
            states = [g.cmd(q) for g in session.all]
            if all(s["active"] and not s["scene"] for s in states):
                break
            for g, s in zip(session.all, states):
                if s["scene"]:
                    # Lines and answers, then a tutorial card between them.
                    if not g.cmd({"cmd": "textbox_next"})["open"]:
                        g.cmd({"cmd": "popup_close"})
            time.sleep(0.7)
        for g in session.all:
            s = g.cmd(q)
            expect(s["active"] and not s["scene"], f"{g.name} has {quest} ({s})")
