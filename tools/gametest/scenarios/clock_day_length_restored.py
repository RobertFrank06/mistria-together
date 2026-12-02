"""L21 of the 1.2.2 review (git history of REVIEW.md): a guest leaves the session and gets its own day length
back, so the host's pace is not kept after the session."""
import time

from gametest import expect
from gametest.scenarios._clock import full

NAME = "clock_day_length_restored"
TAGS = ("clock",)
PLAYERS = 2
SETUP = "farm"


def run(session):
    host, guest = session.host, session.guests[0]
    own = full(host)["mpd"]            # the default day length (the guest's own too)
    host.cmd({"cmd": "setmpd", "value": 30})
    session.connect()
    time.sleep(2)
    expect(full(guest)["mpd"] == 30, "guest adopted the host's day length while online")
    guest.cmd({"cmd": "menu", "action": "off"})
    guest.wait(lambda s: not s.get("online"), "guest offline", 20)
    time.sleep(3)
    got = full(guest)["mpd"]
    expect(got == own, f"after leaving, the guest has its own day length again ({got}, expected {own})")
