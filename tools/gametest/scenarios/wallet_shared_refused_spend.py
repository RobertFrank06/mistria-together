"""X1: a spend the shared wallet cannot cover leaves the guest with the true balance."""
import time

from gametest import expect, expect_equal, until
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
    # The refused 150 is a debt: the next earnings of that guest pay it off.
    guest.cmd({"cmd": "gold", "add": 200})
    expect(wait_gold(host, 150, "debt taken"), f"the host got 200 - 150 debt = 50 more ({gold(host)})")
    expect(wait_gold(guest, 150, "mirror"), f"the guest sees the same balance ({gold(guest)})")

    # Still owed when the host has saved and started again.
    guest.cmd({"cmd": "spend", "amount": 1000})
    until(lambda: owed(host) == 1000, "the debt to be written down", 10)
    host.cmd({"cmd": "save"})
    time.sleep(1)
    host.cmd({"cmd": "quit_to_title"})
    host.wait(lambda s: s.get("title"), "the title", 60)
    time.sleep(1)
    host.cmd({"cmd": "title_load", "file": "autosave"})
    host.wait(lambda s: s.get("in_world"), "the farm loaded", 90)
    expect_equal(owed(host), 1000, "the farm remembers the debt")


def owed(host):
    return sum(f.get("debt", 0) for f in host.cmd({"cmd": "farm_settings"})["ledger"].values())
