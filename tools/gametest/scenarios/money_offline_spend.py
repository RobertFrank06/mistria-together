"""X33: gold a guest spends while its connection is down stays spent after it rejoins."""
import time

from gametest import expect
from gametest.scenarios._wallet import gold, setup_golds, wait_gold, expect_ledger_matches

NAME = "money_offline_spend"
TAGS = ("wallet",)
PLAYERS = 2
HOSTING = {"wallet": "separate"}
SETUP = "farm"


def run(session):
    session.connect()
    host, guest = session.host, session.guests[0]
    setup_golds(session)
    time.sleep(2)
    guest.cmd({"cmd": "session_off"})
    host.wait(lambda s: len(s.get("peers", [])) == 0, "guest gone", 20)
    guest.cmd({"cmd": "spend", "amount": 50})
    expect(gold(guest) == 450, f"the guest spent offline ({gold(guest)})")
    guest.cmd({"cmd": "session_join", "addr": "127.0.0.1"})
    guest.wait(lambda s: (s.get("sync") or {}).get("adopted"), "back on the farm", 60)
    time.sleep(6)
    expect(wait_gold(guest, 450, "guest"), f"the spending is kept after the rejoin ({gold(guest)})")
    expect_ledger_matches(session)
