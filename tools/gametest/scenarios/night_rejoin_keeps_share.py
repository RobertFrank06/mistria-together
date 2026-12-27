"""Separate wallets: the farmhand quits at its overnight summary and is back,
with a new game, while the host still reads its own. It gets its half of the
bin when the host's morning starts, once."""
import time

from gametest import expect, expect_equal, until
from gametest.scenarios._night import cal, finish_night, go_home
from gametest.scenarios._wallet import bin_baselined, bin_same, gold, ledger, setup_golds, wait_gold

NAME = "night_rejoin_keeps_share"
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
    host.cmd({"cmd": "bin_put", "count": 10})
    total = bin_same(session.all)
    share = total // 2
    go_home(session.all)
    c0 = cal(host)
    host.cmd({"cmd": "bed", "action": "sleep"})
    guest.cmd({"cmd": "bed", "action": "sleep"})
    for g in session.all:
        g.wait(lambda s: (s.get("night") or {}).get("eod_button"), f"{g.name}'s summary", 60)
    guest.cmd({"cmd": "quit_to_title"})
    guest.wait(lambda s: s.get("title"), "the farmhand back at the title", 60)
    host.wait(lambda s: len(s.get("peers", [])) == 0, "guest gone", 20)
    # Not join_farmhand: the host's world only comes with its morning.
    guest.cmd({"cmd": "title_join", "addr": "127.0.0.1", "name": ""}, timeout=45)
    guest.wait(lambda s: s.get("in_world") and s.get("online"), "the guest in its game", 60)
    host.wait(lambda s: len(s.get("peers", [])) == 1, "the guest is back", 40)
    expect(cal(host) == c0, "the host is still at its summary")
    finish_night([host], c0)
    until(lambda: gold(host) >= 1000 + total - share, "the host to be paid its half", 15)
    guest.wait(lambda s: (s.get("sync") or {}).get("adopted"), "the host's world", 30)
    wait_gold(guest, 500 + share)
    time.sleep(2)   # no second payment
    expect_equal(gold(guest), 500 + share, f"the farmhand has its old gold plus half the bin ({total}g)")
    until(lambda: any(f.get("gold") == 500 + share for f in ledger(host)["farmhands"].values()), "the ledger to agree", 10)
