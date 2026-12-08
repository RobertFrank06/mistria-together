"""X1: a spend the shared wallet cannot cover leaves the guest with the true balance."""
import time

from gametest import expect
from gametest.scenarios._wallet import gold, wait_gold

NAME = "wallet_shared_refused_spend"
TAGS = ("wallet",)
PLAYERS = 2
SETUP = "farm"


def run(session):
    session.connect()
    host, guest = session.host, session.guests[0]
    guest.cmd({"cmd": "gold", "set": 0})
    time.sleep(2)
    host.cmd({"cmd": "gold", "set": 100})
    host.cmd({"cmd": "wallet", "mode": "shared", "now": True})
    expect(wait_gold(guest, 100, "shared balance"), f"the guest sees 100 ({gold(guest)})")
    guest.cmd({"cmd": "spend", "amount": 150})
    # The local mirror dropped at once; the host refuses and says what is left.
    time.sleep(5)
    expect(wait_gold(guest, 100, "balance back"), f"the guest has the real balance again ({gold(guest)})")
    expect(gold(host) == 100, f"the host's balance is untouched ({gold(host)})")
