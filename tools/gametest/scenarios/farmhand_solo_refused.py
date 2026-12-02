"""Joining from F9 with a solo save loaded is refused and the save is untouched."""
import time

from gametest import expect, sha256
from gametest.scenarios._night import cal, finish_night, go_home

NAME = "farmhand_solo_refused"
TAGS = ("farmhand",)
PLAYERS = 2
# The guest deliberately plays a solo save here (the mod must refuse it).
MODES = ["new", "new"]


def run(session):
    host, solo = session.host, session.guests[0]
    host.cmd({"cmd": "menu", "action": "host"})
    host.wait(lambda s: s.get("online"), "host online", 40)
    info = solo.cmd({"cmd": "save"})
    before = sha256(info["path"])
    solo.cmd({"cmd": "menu", "action": "f9join", "addr": "127.0.0.1"})
    time.sleep(6)
    expect(not solo.state().get("online"), "the solo player did not join")
    expect(sha256(info["path"]) == before, "the solo save is byte-for-byte unchanged")
    # The other ways in skip the menu check: a stale control file or the
    # `mistria-together join` command writes mode "join" for whatever save is
    # loaded. The guest-side gate must refuse it too.
    solo.cmd({"cmd": "menu", "action": "join", "addr": "127.0.0.1"})
    time.sleep(8)
    expect(not solo.state().get("online"), "a raw join with a solo save loaded is refused")
    expect(solo.state().get("sync", {}).get("adopted") is not True, "the host's world was not adopted")
    expect(sha256(info["path"]) == before, "the solo save is still unchanged after the raw join")
    # Saved Friends -> Join used to skip the solo-save check entirely.
    solo.cmd({"cmd": "menu", "action": "friendadd", "name": "Pal", "addr": "127.0.0.1"})
    solo.cmd({"cmd": "menu", "action": "off"})
    solo.cmd({"cmd": "menu", "action": "friendjoin", "index": 0})
    time.sleep(8)
    expect(not solo.state().get("online"), "joining a saved friend with a solo save loaded is refused")
    expect(sha256(info["path"]) == before, "the solo save is still unchanged after the friend join")
    # A whole night alone with the refused joins behind it: the player is still
    # on their own farm (the save itself legitimately changes with the night).
    ident, name = solo.cmd({"cmd": "save_info"})["ident"], solo.cmd({"cmd": "save_info"})["name"]
    host_ident = host.cmd({"cmd": "save_info"})["ident"]
    expect(ident != host_ident, "the solo player has their own farm id, not the host's")
    go_home([solo])
    c0 = cal(solo)
    solo.cmd({"cmd": "bed", "action": "sleep"})
    finish_night([solo], c0)
    time.sleep(3)
    after = solo.cmd({"cmd": "save_info"})
    expect(after["ident"] == ident and after["name"] == name, "after the night the solo player still has their own farm and character")
    expect(not solo.state().get("online") and solo.state().get("sync", {}).get("adopted") is not True,
           "and never went online or adopted the host's world")
