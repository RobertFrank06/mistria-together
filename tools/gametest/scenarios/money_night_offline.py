"""Separate wallets: the farmhand's connection drops and its game goes through a
night alone, which pays it the whole shipping bin; the host's night sold the
same bin. Back on the farm it has the gold the host's ledger knows, not a
second copy of the bin."""
import time

from gametest import expect, expect_equal
from gametest.scenarios._night import cal, finish_night, go_home
from gametest.scenarios._wallet import bin_baselined, bin_same, gold, setup_golds, wait_gold

NAME = "money_night_offline"
TAGS = ("wallet", "night")
PLAYERS = 2
HOSTING = {"wallet": "separate"}
SETUP = "farm"


def run(session):
    session.connect()
    host, guest = session.host, session.guests[0]
    setup_golds(session, 1000, 500)
    bin_baselined(session.all)
    host.cmd({"cmd": "bin_put", "count": 10})
    total = bin_same(session.all)
    go_home(session.all)
    guest.cmd({"cmd": "session_off"})
    host.wait(lambda s: len(s.get("peers", [])) == 0, "guest gone", 20)
    c0 = cal(host)
    for g in session.all:
        g.cmd({"cmd": "bed", "action": "sleep"})
    finish_night(session.all, c0)
    expect_equal(gold(host), 1000 + total, "the host was paid the whole bin")
    print(f"the farmhand's own night left it with {gold(guest)}g")
    guest.cmd({"cmd": "session_join", "addr": "127.0.0.1"})
    guest.wait(lambda s: (s.get("sync") or {}).get("adopted"), "back on the farm", 60)
    time.sleep(3)
    expect(wait_gold(guest, 500, "guest"), f"the bin is not paid twice ({gold(guest)}g)")
