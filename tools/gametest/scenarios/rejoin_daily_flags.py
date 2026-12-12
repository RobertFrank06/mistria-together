"""Once-a-day objects (the espresso machine, restoration objects) are marked
used in the player's own `used_object_today`, which only the morning clears
(`ARI.on_new_day`). A farmhand uses the espresso machine in their house,
leaves, and the host sleeps into the next day alone. Coming back on that new
day, the farmhand should be able to use it again, as after a night slept
together (docs/MECHANICS.md, "Rejoining after the host played days alone").
Written to check that; it may fail today."""
import time

from gametest import dismiss_customization, expect, join_farmhand, settle, teleport, until
from gametest.scenarios._night import cal, finish_night, go_home

NAME = "rejoin_daily_flags"
TAGS = ("farmhand",)
PLAYERS = 2


def run(session):
    host, guest = session.host, session.guests[0]
    host.cmd({"cmd": "session_host"})
    host.wait(lambda s: s.get("online"), "host online", 40)
    join_farmhand(session, guest, "Mia")
    dismiss_customization(guest)
    settle(guest, 60)
    teleport([guest], "player_home", 100, 100)
    at = guest.cmd({"cmd": "place_free", "object": "espresso_machine"})
    x, y = at["x"], at["y"]
    u = guest.cmd({"cmd": "use", "x": x, "y": y})
    expect(u["object"] == "espresso_machine" and u["ready"], f"a fresh espresso machine in the farmhand's house ({u})")
    u = guest.cmd({"cmd": "use", "x": x, "y": y, "go": True})
    expect(u["used"] and not u["ready"], f"used once, not again today ({u})")
    guest.cmd({"cmd": "save"})
    time.sleep(1)
    guest.cmd({"cmd": "quit_to_title"})
    guest.wait(lambda s: s.get("title"), "the farmhand left", 60)
    go_home([host])
    c0 = cal(host)
    host.cmd({"cmd": "bed", "action": "sleep"})
    finish_night([host], c0)
    settle(host, 60)
    join_farmhand(session, guest, "")
    settle(guest, 60)
    expect(cal(guest) == cal(host) != c0, "the farmhand is on the host's new day")
    teleport([guest], "player_home", 100, 100)
    until(lambda: guest.cmd({"cmd": "object_at", "x": x, "y": y})["object"] == "espresso_machine",
          "the farmhand's machine in their house", 20)
    u = guest.cmd({"cmd": "use", "x": x, "y": y})
    expect(u["ready"], f"on the new day the farmhand can use the machine again ({u})")
