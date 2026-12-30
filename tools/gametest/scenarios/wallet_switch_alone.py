"""The host picks another way to share money and the friend leaves: the change still
comes the next morning, though the host sleeps alone."""
from gametest import expect_equal, settle
from gametest.scenarios._night import cal, finish_night, go_home

NAME = "wallet_switch_alone"
TAGS = ("wallet", "night")
PLAYERS = 2


def run(session):
    session.connect()
    host, guest = session.host, session.guests[0]
    host.cmd({"cmd": "wallet", "mode": "separate"})
    guest.cmd({"cmd": "session_off"})
    host.wait(lambda s: not s.get("peers"), "the farmhand left", 20)
    go_home([host])
    c0 = cal(host)
    host.cmd({"cmd": "bed", "action": "sleep"})
    finish_night([host], c0)
    settle(host, 60)
    s = host.cmd({"cmd": "farm_settings"})
    expect_equal((s["wallet"], s["pending"]), ("separate", ""), "the money is separate in the morning")
