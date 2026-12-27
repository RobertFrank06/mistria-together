"""M10 of the 1.2.2 review (git history of REVIEW.md): a night with an empty shipping bin must not swallow or
invent gold for anybody."""
import time

from gametest import expect, expect_equal
from gametest.scenarios._night import cal, finish_night, go_home

from gametest.scenarios._wallet import expect_ledger_matches

NAME = "money_empty_bin"
TAGS = ("wallet",)
PLAYERS = 2
HOSTING = {"wallet": "separate"}
SETUP = "farm"


def run(session):
    session.connect()
    host, guest = session.host, session.guests[0]
    time.sleep(1)
    expect_equal(host.cmd({"cmd": "bin_value"})["value"], 0, "the host's bin is empty")
    expect_equal(guest.cmd({"cmd": "bin_value"})["value"], 0, "the guest's bin is empty")
    host.cmd({"cmd": "gold", "set": 1000})
    guest.cmd({"cmd": "gold", "set": 500})
    time.sleep(1)
    go_home(session.all)
    c0 = cal(host)
    host.cmd({"cmd": "bed", "action": "sleep"})
    guest.cmd({"cmd": "bed", "action": "sleep"})
    finish_night(session.all, c0)
    time.sleep(3)
    expect_equal(host.cmd({"cmd": "gold_get"})["gold"], 1000, "the host's gold is unchanged")
    expect_equal(guest.cmd({"cmd": "gold_get"})["gold"], 500, "the guest's gold is unchanged")
    expect_ledger_matches(session)
