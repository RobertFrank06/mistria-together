"""A guest who left during shared mode sees the shared balance on return.
Leaving moves no gold: the guest is not given its old gold back (N1)."""
import time

from gametest import expect
from gametest.scenarios._wallet import gold, setup_golds, wait_gold, expect_ledger_matches

NAME = "wallet_rejoin"
TAGS = ("wallet",)
PLAYERS = 2
HOSTING = {"wallet": "separate"}
SETUP = "farm"


def run(session):
    session.connect()
    host, guest = session.host, session.guests[0]
    setup_golds(session)
    host.cmd({"cmd": "wallet", "mode": "shared", "now": True})
    time.sleep(2)
    guest.cmd({"cmd": "session_off"})
    guest.wait(lambda s: not s.get("online"), "guest offline", 20)
    time.sleep(1)
    expect(gold(guest) == 1500, f"leaving moved no gold: no old balance restored ({gold(guest)})")
    host.cmd({"cmd": "spend", "amount": 100})
    guest.cmd({"cmd": "session_join", "addr": "127.0.0.1"})
    guest.wait(lambda s: s.get("online"), "guest back", 40)
    expect(wait_gold(guest, 1400, "shared balance"), f"guest sees the shared balance again ({gold(guest)})")
    expect_ledger_matches(session)
