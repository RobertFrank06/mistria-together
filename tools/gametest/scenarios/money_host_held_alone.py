"""The host waits at its summary and the farmhand leaves instead of going to bed: the
host is paid for the bin its game has already emptied."""
import time

from gametest import expect_equal, until
from gametest.scenarios._night import cal, finish_night, go_home
from gametest.scenarios._wallet import bin_baselined, bin_same, gold

NAME = "money_host_held_alone"
TAGS = ("wallet", "night")
PLAYERS = 2
SETUP = "farm"


def run(session):
    session.connect()
    host, guest = session.host, session.guests[0]
    bin_baselined(session.all)
    host.cmd({"cmd": "bin_put", "count": 4})
    total = bin_same(session.all)
    before = gold(host)
    go_home(session.all)
    c0 = cal(host)
    host.cmd({"cmd": "faint"})
    host.wait(lambda s: (s.get("night") or {}).get("eod_button"), "the host's summary", 60)
    time.sleep(6)
    guest.cmd({"cmd": "session_off"})
    host.wait(lambda s: len(s.get("peers", [])) == 0, "the farmhand gone", 30)
    finish_night([host], c0)
    until(lambda: gold(host) != before, "a payment", 15)
    time.sleep(2)
    expect_equal(gold(host) - before, total, "the host is paid the whole bin")
