"""Separate wallets: both go to bed with goods in the bin, the farmhand quits to
the title at its overnight summary, before pressing the button, and the host
finishes the night. When the farmhand joins again it has its old gold plus its
half of the bin."""
from gametest import expect, expect_equal, join_farmhand, until
from gametest.scenarios._night import cal, finish_night, go_home
from gametest.scenarios._wallet import bin_baselined, bin_same, gold, ledger, setup_golds, wait_gold

NAME = "night_leave_keeps_share"
TAGS = ("wallet", "night")
PLAYERS = 2
HOSTING = {"wallet": "separate"}
SETUP = "farm"


def run(session):
    session.connect()
    host, guest = session.host, session.guests[0]
    setup_golds(session, 1000, 500)
    expect(any(f.get("gold") == 500 for f in ledger(host)["farmhands"].values()),
           f"the host's ledger has the farmhand's gold ({ledger(host)})")
    expect_equal(ledger(host)["mode"], "separate", "separate wallets")
    guest.cmd({"cmd": "save"})
    bin_baselined(session.all)
    host.cmd({"cmd": "bin_put", "count": 10})
    total = bin_same(session.all)
    share = total // 2
    expect(share > 0, f"the bin is worth something ({total})")
    go_home(session.all)
    c0 = cal(host)
    host.cmd({"cmd": "bed", "action": "sleep"})
    guest.cmd({"cmd": "bed", "action": "sleep"})
    guest.wait(lambda s: (s.get("night") or {}).get("eod_button"), "the guest's summary", 60)
    host.wait(lambda s: (s.get("night") or {}).get("eod_button"), "the host's summary", 60)
    guest.cmd({"cmd": "quit_to_title"})
    guest.wait(lambda s: s.get("title"), "the farmhand back at the title", 60)
    host.wait(lambda s: len(s.get("peers", [])) == 0, "guest gone", 20)
    finish_night([host], c0)
    until(lambda: gold(host) >= 1000 + total - share, "the host to be paid its half", 15)
    expect_equal(gold(host), 1000 + total - share, "the host got its half")
    join_farmhand(session, guest, "")
    host.wait(lambda s: len(s.get("peers", [])) == 1, "the guest is back", 40)
    wait_gold(guest, 500 + share)
    print("ledger after the rejoin:", ledger(host))
    expect_equal(guest.cmd({"cmd": "save_info"})["name"], "Guest1", "the same farmhand")
    expect_equal(gold(guest), 500 + share, f"the farmhand has its old gold plus half the bin ({total}g)")
