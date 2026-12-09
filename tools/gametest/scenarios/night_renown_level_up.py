"""A night whose summary has a renown level-up (a reward popup the player taps
away) still ends for everybody. The rig's summary_next dismisses that popup; this
was the progress_museum flake (a donation that happened to level up)."""
from gametest import expect
from gametest.scenarios._night import cal, finish_night, go_home

NAME = "night_renown_level_up"
TAGS = ("night",)
PLAYERS = 2
SETUP = "farm"


def run(session):
    session.connect()
    host, guest = session.host, session.guests[0]
    go_home(session.all)
    guest.cmd({"cmd": "renown_gold", "gold": 9999})
    c0 = cal(host)
    host.cmd({"cmd": "bed", "action": "sleep"})
    guest.cmd({"cmd": "bed", "action": "sleep"})
    finish_night(session.all, c0)
    expect(cal(guest) != c0, "the guest is in the new day")
