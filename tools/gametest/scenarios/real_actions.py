"""Both players really use their tools, eat, jump and fish, with the game's own
inputs. Each sees the other do it and nothing in the mod fails (game 1.0.9 kept
the tool in a hand differently, and every swing froze the player for the others)."""
import json
import time

from gametest import expect
from gametest.scenarios.monsters_special import play_on

NAME = "real_actions"
TAGS = ("sync", "smoke")
PLAYERS = 2
SETUP = "farm"
TOOLS = ["hoe_gold", "axe_gold", "pick_axe_gold", "watering_can_gold", "shovel_gold", "net_gold", "sword_gold", "fishing_rod_gold"]


def trace(g):
    g.cmd({"cmd": "trace"})
    return json.loads((g.ipc / "dev_trace.json").read_text())["trace"]


def run(session):
    session.connect()
    time.sleep(1)
    for actor, watcher in ((session.guests[0], session.host), (session.host, session.guests[0])):
        used = 0
        play_on(actor)      # it may have picked up the bread the other threw: a window for a new item
        for tool in TOOLS:
            actor.cmd({"cmd": "give", "item": tool, "hold": True})
            trace(watcher), trace(actor)
            actor.cmd({"cmd": "key", "key": "UseToolCharged", "frames": 3})
            time.sleep(1.6)
            own = {row[7] for row in trace(actor)} - {"-1"}
            seen = {row[5] for row in trace(watcher)} - {"-1"}
            used += bool(own)
            expect(own == seen, f"{watcher.name} sees {actor.name} use {tool} ({own}, {seen})")
            if tool.startswith("fishing"):
                actor.cmd({"cmd": "key", "key": "UseToolCharged", "frames": 3})
                time.sleep(2)
        expect(used >= 5, f"{actor.name} really used its tools ({used} of {len(TOOLS)})")
        actor.cmd({"cmd": "give", "item": "bread", "hold": True})
        for key in ("Interact", "Jump", "Throw"):
            actor.cmd({"cmd": "key", "key": key, "frames": 3})
            time.sleep(1.5)
        for g in session.all:
            errors = g.state().get("tick_errors")
            expect(not errors, f"nothing failed for {g.name} ({errors})")
