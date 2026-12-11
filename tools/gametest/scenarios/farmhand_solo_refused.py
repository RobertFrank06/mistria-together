"""A solo save can never join: the panel offers no join while playing, a raw
join is refused, and the save is untouched."""
import time

from gametest import expect, sha256, settle, until
from gametest.scenarios._night import cal, finish_night, go_home

NAME = "farmhand_solo_refused"
TAGS = ("farmhand",)
PLAYERS = 2
# The guest deliberately plays a solo save here (the mod must refuse it).
MODES = ["new", "new"]


def run(session):
    host, solo = session.host, session.guests[0]
    host.cmd({"cmd": "session_host"})
    host.wait(lambda s: s.get("online"), "host online", 40)
    info = solo.cmd({"cmd": "save"})
    before = sha256(info["path"])
    solo.cmd({"cmd": "ui_open", "page": "panel"})
    # Not paired yet right after a start, the panel first checks the helper.
    until(lambda: solo.cmd({"cmd": "ui_page"})["id"] == "panel", "the panel opens", 10)
    labels = solo.cmd({"cmd": "ui_page"})["labels"]
    expect(not any(l.startswith("Join") for l in labels), f"the panel in a solo game offers no join ({labels})")
    expect("Host this farm" in labels, "only hosting this farm")
    solo.cmd({"cmd": "ui_tap", "label": "Close"})
    # A stale control file writes mode "join" for whatever save is loaded.
    # The guest-side gate must refuse it.
    solo.cmd({"cmd": "session_join", "addr": "127.0.0.1"})
    time.sleep(5)   # nothing must happen: no join
    expect(not solo.state().get("online"), "a raw join with a solo save loaded is refused")
    expect(solo.state().get("sync", {}).get("adopted") is not True, "the host's world was not adopted")
    expect(sha256(info["path"]) == before, "the solo save is still unchanged after the raw join")
    solo.cmd({"cmd": "session_off"})
    # A whole night alone with the refused joins behind it: the player is still
    # on their own farm (the save itself legitimately changes with the night).
    ident, name = solo.cmd({"cmd": "save_info"})["ident"], solo.cmd({"cmd": "save_info"})["name"]
    host_ident = host.cmd({"cmd": "save_info"})["ident"]
    expect(ident != host_ident, "the solo player has their own farm id, not the host's")
    go_home([solo])
    c0 = cal(solo)
    solo.cmd({"cmd": "bed", "action": "sleep"})
    finish_night([solo], c0)
    settle(solo, 30)
    after = solo.cmd({"cmd": "save_info"})
    expect(after["ident"] == ident and after["name"] == name, "after the night the solo player still has their own farm and character")
    expect(not solo.state().get("online") and solo.state().get("sync", {}).get("adopted") is not True,
           "and never went online or adopted the host's world")
