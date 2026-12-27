"""X33, shared wallet: gold a guest spends while its connection is down is
taken from the shared pool when it rejoins (not refunded by the host's balance)."""
import time

from gametest import expect
from gametest.scenarios._wallet import gold, setup_golds, wait_gold, expect_ledger_matches

NAME = "money_offline_spend_shared"
TAGS = ("wallet",)
PLAYERS = 2
HOSTING = {"wallet": "separate"}
SETUP = "farm"


def run(session):
    session.connect()
    host, guest = session.host, session.guests[0]
    setup_golds(session)
    host.cmd({"cmd": "wallet", "mode": "shared", "now": True})
    expect(wait_gold(guest, 1500, "pool"), f"guest sees the pool ({gold(guest)})")
    time.sleep(2)
    guest.cmd({"cmd": "session_off"})
    host.wait(lambda s: len(s.get("peers", [])) == 0, "guest gone", 20)
    guest.cmd({"cmd": "spend", "amount": 50})
    expect(gold(guest) == 1450, f"the guest spent offline ({gold(guest)})")
    host.cmd({"cmd": "spend", "amount": 100})   # the pool also moves meanwhile
    guest.cmd({"cmd": "session_join", "addr": "127.0.0.1"})
    guest.wait(lambda s: (s.get("sync") or {}).get("adopted"), "back on the farm", 60)
    expect(wait_gold(host, 1350, "host"), f"the offline spending left the pool ({gold(host)})")
    expect(wait_gold(guest, 1350, "guest"), f"the guest shows the pool ({gold(guest)})")
    time.sleep(3)
    expect(gold(host) == 1350 and gold(guest) == 1350, f"stable at 1350 ({gold(host)}, {gold(guest)})")
    expect_ledger_matches(session)
