"""With separate money the shipping bin pays each player for what they put in, once."""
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
    of_host = bin_same(session.all)
    guest.cmd({"cmd": "bin_put", "count": 3})
    total = of_host // 5 * 8
    until(lambda: all(g.cmd({"cmd": "bin_value"})["value"] == total for g in session.all), "both players' things in the bin", 15)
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
    expect_equal(gain_g, total - of_host, "the farmhand is paid for its three")
    expect_equal(gain_h, of_host, "and the host for its five")
    expect_equal(gain_h + gain_g, total, "no double payment")
    expect_ledger_matches(session)
