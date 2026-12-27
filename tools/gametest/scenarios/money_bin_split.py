"""The shipping bin's value is split between the players; nobody is paid twice."""
import time

from gametest import expect, expect_equal, until
from gametest.scenarios._night import cal, finish_night, go_home

from gametest.scenarios._wallet import bin_baselined, bin_same, expect_ledger_matches

NAME = "money_bin_split"
TAGS = ("wallet",)
QUICK = True
PLAYERS = 2
HOSTING = {"wallet": "separate"}
SETUP = "farm"


def run(session):
    session.connect()
    host, guest = session.host, session.guests[0]
    bin_baselined(session.all)
    host.cmd({"cmd": "bin_put", "count": 5})
    total = bin_same(session.all)
    expect(total > 0, f"the bin is worth something ({total})")
    expect_equal(guest.cmd({"cmd": "bin_value"})["value"], total, "the guest sees the same bin")
    g0 = {g.name: g.cmd({"cmd": "gold_get"})["gold"] for g in session.all}
    go_home(session.all)
    c0 = cal(host)
    host.cmd({"cmd": "bed", "action": "sleep"})
    guest.cmd({"cmd": "bed", "action": "sleep"})
    finish_night(session.all, c0)
    until(lambda: sum(g.cmd({"cmd": "gold_get"})["gold"] for g in session.all) >= sum(g0.values()) + total,
          "the bin to be paid", 15)
    time.sleep(1.5)   # a second payment would come right after the first
    g1 = {g.name: g.cmd({"cmd": "gold_get"})["gold"] for g in session.all}
    gain_h, gain_g = g1[host.name] - g0[host.name], g1[guest.name] - g0[guest.name]
    expect_equal(gain_g, total // 2, "guest got half")
    expect_equal(gain_h, total - total // 2, "host got the other half (odd coin to the host)")
    expect_equal(gain_h + gain_g, total, "no double payment")
    expect_ledger_matches(session)
