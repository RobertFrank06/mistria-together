"""R3: a farmhand that never earns or spends anything is still in the host's
ledger, so switching the wallet neither destroys its gold nor leaves it stuck
in shared mode after switching back."""
from gametest import expect, expect_equal, until
from gametest.scenarios._wallet import gold, ledger, wait_gold

NAME = "wallet_untouched_farmhand"
TAGS = ("wallet",)
PLAYERS = 2
HOSTING = {"wallet": "separate"}
SETUP = "farm"


def entry(host):
    farmhands = ledger(host).get("farmhands") or {}
    return list(farmhands.values())[0] if farmhands else {}


def run(session):
    session.connect()
    host, guest = session.host, session.guests[0]
    # The guest does nothing at all with its gold from here on.
    own = gold(guest)
    host.cmd({"cmd": "gold", "set": 1000})
    until(lambda: entry(host).get("gold") == own, f"the ledger has the untouched farmhand at {own}", 10)
    expect_equal(entry(host).get("gold"), own, "an untouched farmhand is in the ledger")

    host.cmd({"cmd": "wallet", "mode": "shared", "now": True})
    expect(wait_gold(host, 1000 + own), f"the pool includes the farmhand's gold ({gold(host)} == {1000 + own})")
    expect(wait_gold(guest, 1000 + own), f"the guest sees the pool ({gold(guest)})")

    host.cmd({"cmd": "wallet", "mode": "separate", "now": True})
    until(lambda: ledger(guest)["mode"] == "separate", "the guest is told about separate wallets", 10)
    share = entry(host)["gold"]
    expect(wait_gold(guest, share), f"the guest has its share ({gold(guest)} == {share})")
    guest.cmd({"cmd": "spend", "amount": 10})
    expect(wait_gold(guest, share - 10), f"a purchase changes the guest's gold again ({gold(guest)})")
    until(lambda: entry(host).get("gold") == share - 10, "and reaches the ledger", 10)
    expect_equal(gold(host) + gold(guest), 1000 + own - 10, "no gold was created or destroyed")
