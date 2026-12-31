"""Separate money: a farmhand puts something into the shipping bin and leaves. The host
sleeps alone and is paid for its own things only; the farmhand finds its gold on coming
back, once."""
import time

from gametest import expect_equal, join_farmhand
from gametest.scenarios._night import cal, finish_night, go_home
from gametest.scenarios._wallet import bin_baselined, both_ship, gold, setup_golds, wait_gold

NAME = "money_bin_absent"
TAGS = ("wallet", "night")
PLAYERS = 2
HOSTING = {"wallet": "separate"}
SETUP = "farm"


def run(session):
    session.connect()
    host, guest = session.host, session.guests[0]
    setup_golds(session, 1000, 500)
    guest.cmd({"cmd": "save"})
    bin_baselined(session.all)
    half = both_ship(session, 4) // 2
    guest.cmd({"cmd": "quit_to_title"})
    guest.wait(lambda s: s.get("title"), "the farmhand back at the title", 60)
    host.wait(lambda s: len(s.get("peers", [])) == 0, "guest gone", 20)
    go_home([host])
    c0 = cal(host)
    host.cmd({"cmd": "bed", "action": "sleep"})
    finish_night([host], c0)
    wait_gold(host, 1000 + half)
    expect_equal(gold(host), 1000 + half, "the host is paid for its own things")
    join_farmhand(session, guest, "")
    wait_gold(guest, 500 + half)
    time.sleep(2)
    expect_equal(gold(guest), 500 + half, "the farmhand gets what its things brought")
    expect_equal(gold(host), 1000 + half, "and the host nothing more")
