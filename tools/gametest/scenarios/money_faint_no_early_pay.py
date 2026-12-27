"""A guest who faints is not paid at that moment, only when the night runs."""
import time

from gametest import Failure, expect, until
from gametest.scenarios._night import cal, finish_night, go_home

from gametest.scenarios._wallet import bin_baselined, bin_same, expect_ledger_matches

NAME = "money_faint_no_early_pay"
TAGS = ("wallet",)
PLAYERS = 2
HOSTING = {"wallet": "separate"}
SETUP = "farm"


def run(session):
    session.connect()
    host, guest = session.host, session.guests[0]
    bin_baselined(session.all)
    host.cmd({"cmd": "bin_put", "count": 4})
    total = bin_same(session.all)
    g0 = guest.cmd({"cmd": "gold_get"})["gold"]
    go_home(session.all)
    c0 = cal(host)
    guest.cmd({"cmd": "faint"})
    guest.wait(lambda s: (s.get("night") or {}).get("eod_button"), "summary", 60)
    time.sleep(2)
    expect(guest.cmd({"cmd": "gold_get"})["gold"] == g0, "no payout while waiting at the summary")
    host.cmd({"cmd": "bed", "action": "sleep"})
    finish_night(session.all, c0)
    try:
        until(lambda: guest.cmd({"cmd": "gold_get"})["gold"] - g0 >= total // 2, "the share to be paid", 15, step=0.3)
    except Failure:
        pass   # reported below
    time.sleep(1)
    expect(guest.cmd({"cmd": "gold_get"})["gold"] - g0 == total // 2, "paid the share after the night")
    expect_ledger_matches(session)
