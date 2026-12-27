"""The host goes away before a new farmhand ever got its farm: the farmhand is told
that this is not the host's farm, and gets the way back."""
from gametest import expect, until

NAME = "join_never_arrives"
TAGS = ("farmhand",)
PLAYERS = 2
SETUP = "farm"


def notice(g):
    return g.cmd({"cmd": "offline_notice"})


def run(session):
    session.connect()
    host, guest = session.host, session.guests[0]
    # As if the farm had never been loaded here.
    guest.cmd({"cmd": "hold_apply", "on": True})
    guest.cmd({"cmd": "never_joined"})
    host.kill()
    guest.wait(lambda s: not s.get("online"), "the session is gone", 40)
    expect(notice(guest)["shown"] == 0, "not at once: the line may come back")
    until(lambda: notice(guest)["shown"] >= 1, "the notice", 60, step=1)
    expect(notice(guest)["popup"], "with the way back to the title")
