"""X22: a guest whose connection drops while both wait at their summary does not
make the night start twice with an empty bin; both players are paid their share."""
import time

from gametest import expect, expect_equal, until
from gametest.scenarios._wallet import bin_baselined, bin_same
from gametest.scenarios._night import cal, finish_night, go_home

NAME = "night_drop_at_summary"
TAGS = ("night", "wallet")
PLAYERS = 2
HOSTING = {"wallet": "separate"}
SETUP = "farm"


def run(session):
    session.connect()
    host, guest = session.host, session.guests[0]
    bin_baselined(session.all)
    host.cmd({"cmd": "bin_put", "count": 10})
    total = bin_same(session.all)
    expect(total > 0, f"the bin is worth something ({total})")
    g0 = {g.name: g.cmd({"cmd": "gold_get"})["gold"] for g in session.all}
    go_home(session.all)
    c0 = cal(host)
    host.cmd({"cmd": "bed", "action": "sleep"})
    guest.cmd({"cmd": "bed", "action": "sleep"})
    host.wait(lambda s: (s.get("night") or {}).get("gate_open"), "the night is announced", 60)
    guest.wait(lambda s: (s.get("night") or {}).get("eod_button"), "the guest's summary", 60)
    host.wait(lambda s: (s.get("night") or {}).get("eod_button"), "the host's summary", 60)
    # A short connection loss while both wait at the summary.
    guest.cmd({"cmd": "session_off"})
    host.wait(lambda s: len(s.get("peers", [])) == 0, "guest gone", 20)
    guest.cmd({"cmd": "session_join", "addr": "127.0.0.1"})
    host.wait(lambda s: len(s.get("peers", [])) == 1, "the guest is back", 40)
    time.sleep(6)   # the host's ledger message reaches the guest before it taps (X33 is the race)
    finish_night(session.all, c0)
    until(lambda: sum(g.cmd({"cmd": "gold_get"})["gold"] for g in session.all) >= sum(g0.values()) + total,
          "the bin to be paid", 15)
    time.sleep(2)   # a second payment would come right after the first
    g1 = {g.name: g.cmd({"cmd": "gold_get"})["gold"] for g in session.all}
    gain_h, gain_g = g1[host.name] - g0[host.name], g1[guest.name] - g0[guest.name]
    expect_equal(gain_h + gain_g, total, "the bin was paid out once")
    expect(gain_g > 0, f"the guest was paid ({gain_g})")
