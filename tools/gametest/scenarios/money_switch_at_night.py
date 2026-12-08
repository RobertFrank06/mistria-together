"""X30: when the wallet becomes shared in the morning, the guest's share of the
shipping bin is part of the pool."""
import time

from gametest import expect
from gametest.scenarios._night import cal, finish_night, go_home
from gametest.scenarios._wallet import gold, setup_golds, wait_gold

NAME = "money_switch_at_night"
TAGS = ("wallet",)
PLAYERS = 2
SETUP = "farm"


def run(session):
    session.connect()
    host, guest = session.host, session.guests[0]
    setup_golds(session)
    time.sleep(5)   # let the storage scan baseline the bin first
    host.cmd({"cmd": "bin_put", "count": 10})
    time.sleep(5)
    total = host.cmd({"cmd": "bin_value"})["value"]
    expect(total > 0, f"the bin is worth something ({total})")
    pool = 1500 + total
    host.cmd({"cmd": "wallet", "mode": "shared"})
    go_home(session.all)
    c0 = cal(host)
    host.cmd({"cmd": "bed", "action": "sleep"})
    guest.cmd({"cmd": "bed", "action": "sleep"})
    finish_night(session.all, c0)
    time.sleep(6)
    expect(wait_gold(host, pool, "host"), f"host holds the pool ({gold(host)} of {pool})")
    expect(wait_gold(guest, pool, "guest"), f"guest sees the pool ({gold(guest)} of {pool})")
