"""The host faints before the farmhand goes to bed: its summary empties the shipping
bin long before the night is announced. What was in it is still paid."""
import time

from gametest import expect_equal, until
from gametest.scenarios._night import cal, finish_night, go_home
from gametest.scenarios._wallet import bin_baselined, bin_same, expect_ledger_matches, gold

NAME = "money_host_faints_bin"
TAGS = ("wallet", "night")
PLAYERS = 2
HOSTING = {"wallet": "separate"}
SETUP = "farm"


def run(session):
    session.connect()
    host, guest = session.host, session.guests[0]
    bin_baselined(session.all)
    host.cmd({"cmd": "bin_put", "count": 4})
    total = bin_same(session.all)
    before = gold(host) + gold(guest)
    go_home(session.all)
    c0 = cal(host)
    host.cmd({"cmd": "faint"})
    host.wait(lambda s: (s.get("night") or {}).get("eod_button"), "the host's summary", 60)
    time.sleep(6)
    guest.cmd({"cmd": "bed", "action": "sleep"})
    finish_night(session.all, c0)
    until(lambda: gold(host) + gold(guest) != before, "a payment", 15)
    time.sleep(2)
    expect_equal(gold(host) + gold(guest) - before, total, "the whole bin was paid, once")
    expect_ledger_matches(session)
