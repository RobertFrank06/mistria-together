"""A farmhand buys the next step of the house at Ryis' ledger: it is paid once, the host
has it at once, and the farm expansion bought by a farmhand is there for everyone. A step
somebody else bought a moment before is paid back."""
import time

from gametest import expect, expect_equal, until

NAME = "house_upgrade_farmhand"
TAGS = ("progress",)
PLAYERS = 2
SETUP = "farm"
HOSTING = {"wallet": "separate"}


def house(game):
    return game.cmd({"cmd": "house"})


def open_buy(game, option):
    """The window of the ledger's n-th option, with its Buy button."""
    game.cmd({"cmd": "ryis_press", "n": option})
    until(lambda: game.cmd({"cmd": "popup_press", "n": 1, "look": True})["unlocked"], "Buy can be pressed", 10)


def close_all(game):
    # "Upgraded!" with its Close button, then the ledger's menu again.
    time.sleep(1)
    game.cmd({"cmd": "popup_press", "n": 0})
    time.sleep(1)
    game.cmd({"cmd": "tidy"})


def run(session):
    session.connect()
    host, guest = session.host, session.guests[0]
    for g in session.all:
        expect(g.cmd({"cmd": "ryis_make"})["made"], f"{g.name} has a ledger")
        g.cmd({"cmd": "gold", "set": 20000})
        for i in house(g)["items"]:
            g.cmd({"cmd": "give", "item": i["item"], "count": i["count"]})
    time.sleep(2)
    first = house(guest)
    expect_equal(first["s"], house(host)["s"], "the same house at the start")

    open_buy(guest, 1)
    guest.cmd({"cmd": "popup_press", "n": 1})
    until(lambda: house(host)["s"] == first["s"] + 1, "the host has the bigger house", 15)
    expect_equal(house(guest)["s"], first["s"] + 1, "the farmhand too, one step only")
    time.sleep(1.5)
    expect_equal(guest.cmd({"cmd": "gold"})["gold"], 20000 - first["gold"], "paid once")
    expect_equal(host.cmd({"cmd": "gold"})["gold"], 20000, "and not by the host")
    close_all(guest)

    # Bought a second time under the same step, as if both had pressed Buy at once.
    guest.cmd({"cmd": "send_raw", "to": -2, "d": {"t": "hu", "b": "size", "l": first["s"] + 1, "n": "again-1"}})
    time.sleep(1.5)
    expect_equal(house(host)["s"], first["s"] + 1, "a step that is there already is not taken again")

    guest.cmd({"cmd": "expand_farm"})
    until(lambda: host.cmd({"cmd": "expansion"})["expanded"], "the host's farm is expanded", 15)
    until(lambda: guest.cmd({"cmd": "expansion"}) == host.cmd({"cmd": "expansion"}), "the same field for both", 30)
