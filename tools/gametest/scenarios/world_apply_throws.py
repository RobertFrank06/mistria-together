"""V7: a snapshot whose apply throws outside the per-location loads counts as a
failed attempt too: three, then the farmhand is told, instead of asking for
ever with a half-replaced world."""
import time

from gametest import expect, until

NAME = "world_apply_throws"
THROWS = True
TAGS = ("farmhand", "sync")
PLAYERS = 2
MODES = ["new", "title"]


def run(session):
    host, guest = session.host, session.guests[0]
    host.cmd({"cmd": "session_host"})
    host.wait(lambda s: s.get("online"), "host online", 40)
    guest.cmd({"cmd": "apply_throws", "on": True})
    guest.cmd({"cmd": "title_join", "addr": "127.0.0.1", "name": "Mia"})
    guest.wait(lambda s: s.get("in_world") and s.get("online"), "guest in the world", 90)
    until(lambda: guest.cmd({"cmd": "offline_notice"})["load_failed"] != "", "the could-not-load notice", 60, step=1)
    snaps = host.state()["sync"]["snaps"]
    expect(3 <= snaps <= 4, f"the host sent the world only a few times ({snaps})")
    time.sleep(15)  # nothing more may happen
    expect(host.state()["sync"]["snaps"] == snaps, "the guest stopped asking for the world")
    expect(not guest.state()["sync"]["adopted"], "and never counted it as adopted")
