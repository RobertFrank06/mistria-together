"""N5: when the host's game dies, a farmhand is told that nothing is saved and
is offered the way back; its save files do not change meanwhile."""
import time

from gametest import expect, until

NAME = "host_gone_notice"
TAGS = ("farmhand",)
PLAYERS = 2
SETUP = "farm"


def notice(g):
    return g.cmd({"cmd": "offline_notice"})


def run(session):
    session.connect()
    host, guest = session.host, session.guests[0]
    guest.cmd({"cmd": "save"})
    time.sleep(2)
    before = guest.save_files()
    expect(bool(before), "the farmhand has save files")
    host.kill()
    guest.wait(lambda s: not s.get("online"), "guest notices the session is gone", 30)
    # The notice comes about 30 seconds after the session is lost.
    until(lambda: notice(guest)["shown"] >= 1, "the host-gone notice", 50, step=1)
    expect(notice(guest)["popup"], "it is on screen with the way back to the title")
    guest.cmd({"cmd": "save"})
    time.sleep(2)
    expect(guest.save_files() == before, "nothing was saved while the host was gone")
