"""Animal products with a farmhand: a grown, fed and petted chicken lays
overnight; the game drops the egg on the coop floor (`grid.lost_items`) in
the new day. A farmhand who goes into the coop first must find the egg and be
able to take it; then the host finds it gone.

Fails until TODO.md item 1b is fixed (found 2026-12-09 with the playtest
tool): the egg exists only in the host's game. A farmhand alone in the coop
finds nothing; the host picks it up on walking in."""
import time

from gametest import expect, settle
from gametest.scenarios._night import cal, finish_night, go_home

NAME = "animal_products"
TAGS = ("animals", "items")
PLAYERS = 2
SETUP = "farm"
MANUAL = True   # a known gap (TODO.md 1b); run it by name


def eggs(g):
    return [i for i in g.cmd({"cmd": "items_near"})["items"] if "egg" in i["item"].lower()]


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
    time.sleep(4)
    settle(guest, 30)
    deadline = time.time() + 10
    while time.time() < deadline and not eggs(guest):
        time.sleep(0.5)
    f = eggs(guest)
    print(f"    the farmhand, alone in the coop, sees {f}")
    expect(len(f) >= 1, "the farmhand finds the egg")
    guest.cmd({"cmd": "pickup_nearest"})
    time.sleep(2)
    host.cmd({"cmd": "goto_dyn", "dyn": dyn})
    time.sleep(4)
    settle(host, 30)
    expect(len(eggs(host)) == len(f) - 1, "the egg the farmhand took is gone for the host")
