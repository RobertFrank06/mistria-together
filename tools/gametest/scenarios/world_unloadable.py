"""N7: a host world that fails to load the same way every time is not
re-downloaded forever: after three attempts the farmhand is told why and
offered the way back to the title."""
import time

from gametest import expect, until

NAME = "world_unloadable"
TAGS = ("farmhand", "sync")
PLAYERS = 2
MODES = ["new", "title"]


def run(session):
    host, guest = session.host, session.guests[0]
    host.cmd({"cmd": "menu", "action": "host"})
    host.wait(lambda s: s.get("online"), "host online", 40)
    host.cmd({"cmd": "corrupt_snapshot", "room": "farm"})
    guest.cmd({"cmd": "title_join", "addr": "127.0.0.1", "name": "Mia"})
    guest.wait(lambda s: s.get("in_world") and s.get("online"), "guest in the world", 90)
    until(lambda: guest.cmd({"cmd": "offline_notice"})["load_failed"] != "", "the could-not-load notice", 60, step=1)
    n = guest.cmd({"cmd": "offline_notice"})
    expect("Could not load the host's farm (farm)" in n["load_failed"], f"the notice names the place ({n['load_failed']})")
    expect(n["shown"] >= 1 and n["popup"], "it is on screen")
    snaps = host.state()["sync"]["snaps"]
    expect(3 <= snaps <= 4, f"the host sent the world only a few times ({snaps})")
    time.sleep(15)
    expect(host.state()["sync"]["snaps"] == snaps, "the guest stopped asking for the world")
    expect(not guest.state()["sync"]["adopted"], "and never counted it as adopted")
