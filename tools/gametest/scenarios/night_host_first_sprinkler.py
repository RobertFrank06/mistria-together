"""The host's day ends early (here it faints): its game waters around the water sprites
then. What a farmhand plants there in the rest of the day is watered that night too."""
import time

from gametest import expect, expect_equal, until
from gametest.scenarios._night import cal, finish_night, go_home

NAME = "night_host_first_sprinkler"
TAGS = ("night", "sync")
PLAYERS = 2
SETUP = "farm"


def run(session):
    session.connect()
    host, guest = session.host, session.guests[0]
    at = host.cmd({"cmd": "place_free", "object": "water_sprite_statue_v1"})
    x, y = at["x"], at["y"]
    # One plot before, or the sprite has nothing to do and uses nothing.
    spots = [(x + 4, y), (x - 4, y), (x, y + 4), (x, y - 4)]
    done = [c for c in spots if host.cmd({"cmd": "till", "x": c[0], "y": c[1]}) is not None
            and host.cmd({"cmd": "plant", "x": c[0], "y": c[1]})["planted"]]
    expect(done, "a turnip beside the sprite")
    host.cmd({"cmd": "weather", "w": 0})
    host.cmd({"cmd": "essence_put", "x": x, "y": y, "item": "essence_stone_large"})
    had = host.cmd({"cmd": "essence_get", "x": x, "y": y})["supply"]
    expect(had > 1, f"the sprite has charges to spare ({had})")
    until(lambda: guest.cmd({"cmd": "crop_get", "x": done[0][0], "y": done[0][1]})["days"] == 0, "it at the farmhand", 10)
    host.cmd({"cmd": "faint"})
    host.wait(lambda s: (s.get("night") or {}).get("eod_button"), "the host at its summary", 60)
    late = None
    for c in [(x + 2, y + 4), (x - 2, y + 4), (x + 4, y + 4), (x + 4, y - 4), (x - 4, y - 4), (x + 4, y + 2)]:
        guest.cmd({"cmd": "till", "x": c[0], "y": c[1]})
        if c not in done and guest.cmd({"cmd": "plant", "x": c[0], "y": c[1]})["planted"]:
            late = c
            break
    expect(late is not None, f"the farmhand plants another at {late}")
    until(lambda: host.cmd({"cmd": "crop_get", "x": late[0], "y": late[1]})["days"] == 0, "it on the host's farm", 10)
    go_home([guest])
    c0 = cal(host)
    guest.cmd({"cmd": "bed", "action": "sleep"})
    finish_night(session.all, c0)
    time.sleep(1)
    crop = lambda c: host.cmd({"cmd": "crop_get", "x": c[0], "y": c[1]})["days"]
    expect_equal(crop(done[0]), 1, "the first one grew")
    expect_equal(crop(late), 1, "and so did the one planted later")
    expect_equal(host.cmd({"cmd": "essence_get", "x": x, "y": y})["supply"], had - 1, "for one charge")
