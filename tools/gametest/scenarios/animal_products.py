"""Animal products with a farmhand: a grown, fed and petted chicken lays
overnight; the game drops the egg on the coop floor (`grid.lost_items`) in
the new day. A farmhand who goes into the coop first must find the egg and be
able to take it; then the host finds it gone.

The host tracks the floor list (`lost_items`) as shared items (TODO 1b,
found 2026-12-09 with the playtest tool)."""
import time

from gametest import expect, settle
from gametest.scenarios._night import cal, finish_night, go_home

NAME = "animal_products"
TAGS = ("animals", "items")
PLAYERS = 2
SETUP = "farm"


def eggs(g):
    return [i for i in g.cmd({"cmd": "items_near"})["items"] if "egg" in i["item"].lower()]


def bag(g):
    return g.cmd({"cmd": "inv_count", "item": "egg"})["count"]


def night(session):
    host = session.host
    go_home(session.all)
    c0 = cal(host)
    for g in session.all:
        g.cmd({"cmd": "bed", "action": "sleep"})
    finish_night(session.all, c0)
    for g in session.all:
        settle(g, 60)


def run(session):
    session.connect()
    host, guest = session.host, session.guests[0]
    host.cmd({"cmd": "animal_add"})
    # The farmhand gets the coop and its chicken with the morning snapshot.
    night(session)
    expect(guest.cmd({"cmd": "animals"})["count"] >= 1, "the farmhand has the chicken")
    # Both games age and feed their animals alike in play.
    for g in session.all:
        g.cmd({"cmd": "animal_ready"})
    night(session)
    dyn = host.cmd({"cmd": "coops"})["dyns"][0]
    guest.cmd({"cmd": "goto_dyn", "dyn": dyn})
    # Walking in may pick the egg up at once; the game then shows its "new
    # item" card, which pauses the farmhand's game.
    deadline = time.time() + 15
    while time.time() < deadline:
        guest.cmd({"cmd": "popup_close"})
        if eggs(guest) or bag(guest) > 0:
            break
        time.sleep(0.5)
    f = eggs(guest)
    print(f"    the farmhand, alone in the coop, sees {f}, carries {bag(guest)}")
    expect(len(f) >= 1 or bag(guest) >= 1, "the farmhand finds the egg")
    if f:
        guest.cmd({"cmd": "pickup_nearest"})
    deadline = time.time() + 10
    while time.time() < deadline and bag(guest) < 1:
        guest.cmd({"cmd": "popup_close"})
        time.sleep(0.5)
    taken = bag(guest)
    expect(taken >= 1, f"the farmhand took the egg ({taken})")
    left = len(eggs(guest))
    host.cmd({"cmd": "goto_dyn", "dyn": dyn})
    time.sleep(4)
    settle(host, 30)
    h = len(eggs(host))
    print(f"    the host then sees {h} egg(s) on the floor, carries {bag(host)}")
    expect(h == left and bag(host) == 0, "the egg the farmhand took is gone for the host")
