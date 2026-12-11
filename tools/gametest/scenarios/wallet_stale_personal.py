"""H1 of the 1.2.2 review (git history of REVIEW.md): a guest who missed a switch back to separate while offline
must not have an old gold value restored at the start of every later session."""
import time

from gametest import expect
from gametest.scenarios._wallet import gold, setup_golds, wait_gold, expect_ledger_matches

NAME = "wallet_stale_personal"
TAGS = ("wallet",)
PLAYERS = 2
SETUP = "farm"


def rejoin(guest):
    guest.cmd({"cmd": "session_off"})
    guest.wait(lambda s: not s.get("online"), "guest offline", 20)
    guest.cmd({"cmd": "session_join", "addr": "127.0.0.1"})
    guest.wait(lambda s: s.get("online"), "guest back", 40)
    guest.wait(lambda s: (s.get("sync") or {}).get("adopted"), "world adopted", 40)


def run(session):
    session.connect()
    host, guest = session.host, session.guests[0]
    setup_golds(session)                                   # host 1000, guest 500
    host.cmd({"cmd": "wallet", "mode": "shared", "now": True})
    time.sleep(2)
    # The guest leaves while the wallet is shared, then the host switches back
    # to separate while the guest is away: the guest never sees that message.
    guest.cmd({"cmd": "session_off"})
    guest.wait(lambda s: not s.get("online"), "guest offline", 20)
    host.cmd({"cmd": "wallet", "mode": "separate", "now": True})
    time.sleep(2)
    guest.cmd({"cmd": "session_join", "addr": "127.0.0.1"})
    guest.wait(lambda s: s.get("online"), "guest back", 40)
    time.sleep(1.5)
    # The guest now earns gold in the separate wallet...
    guest.cmd({"cmd": "gold", "set": 800})
    time.sleep(2)
    # ...and must keep it over two more sessions (before the fix the old
    # put-aside value came back at the start of each one).
    for n in (1, 2):
        rejoin(guest)
        time.sleep(1.5)   # an old value would arrive right after the join
        expect(wait_gold(guest, 800, "kept gold"), f"session {n}: the guest still has 800, not an old value ({gold(guest)})")
    expect_ledger_matches(session)
