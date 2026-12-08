"""X52: a guest is not allowed to use wallpaper; the host is."""
from gametest import expect

NAME = "decor_guest_refused"
TAGS = ("progress",)
PLAYERS = 2
SETUP = "farm"


def run(session):
    session.connect()
    host, guest = session.host, session.guests[0]
    expect(host.cmd({"cmd": "wallpaper_guard"})["allowed"], "the host may redecorate")
    expect(not guest.cmd({"cmd": "wallpaper_guard"})["allowed"], "the guest may not")
