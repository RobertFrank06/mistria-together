"""Both players see the same shop stock on the same day: the daily random
stock is seeded by the farm's id and the day (`Stores.gml`), which a farmhand
shares. Compared on the first day, when both have the same progress."""
from gametest import expect

NAME = "shop_stock_same"
TAGS = ("farmhand",)
PLAYERS = 2
SETUP = "farm"


def run(session):
    session.connect()
    host, guest = session.host, session.guests[0]
    h = host.cmd({"cmd": "store_stock"})
    f = guest.cmd({"cmd": "store_stock"})
    for store in sorted(h):
        print(f"    {store}: host {len(h[store])}, farmhand {len(f.get(store, []))}")
    diff = {s: sorted(set(h[s]) ^ set(f.get(s, []))) for s in h if sorted(h[s]) != sorted(f.get(s, []))}
    expect(not diff, f"the same stock in every store (differs: {diff})")
