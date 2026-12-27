"""Shared wallet: nobody can spend below zero when two purchases race."""
from gametest import expect, until
from gametest.scenarios._wallet import gold, setup_golds, wait_gold, expect_ledger_matches

NAME = "wallet_shared_floor"
TAGS = ("wallet",)
PLAYERS = 2
HOSTING = {"wallet": "separate"}
SETUP = "farm"


def run(session):
    session.connect()
    host, guest = session.host, session.guests[0]
    setup_golds(session, 100, 100)
    host.cmd({"cmd": "wallet", "mode": "shared", "now": True})
    expect(wait_gold(guest, 200, "guest sees the pot"), f"the guest sees the shared balance first ({gold(guest)})")
    # 200 in the pot; both try to spend 150.
    guest.cmd({"cmd": "spend", "amount": 150})
    host.cmd({"cmd": "spend", "amount": 150})
    until(lambda: gold(host) == gold(guest) and gold(host) in (0, 50), "both machines to agree on the balance")
    h, g = gold(host), gold(guest)
    expect(h >= 0 and g >= 0, f"never below zero ({h}, {g})")
    expect(h == g, f"everyone agrees on the balance ({h}, {g})")
    # The guest's request is refused if it arrives second; the host's own
    # purchase cannot be undone, so it is clamped at zero instead.
    expect(h in (0, 50), f"at most the pot was spent ({h})")
    expect_ledger_matches(session)
