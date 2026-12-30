"""Two players sell the same animal in the same moment, over a slow connection: the farm is
paid once."""
import os
import time

from gametest import animals_ready, expect_equal, until
from gametest.scenarios.animal_trade_guest import animals, purse

NAME = "animal_sold_twice"
TAGS = ("animals", "wallet")
PLAYERS = 2
SETUP = "farm"
FPS = 60


def run(session):
    host, guest = session.all
    host.cmd({"cmd": "animal_add"})
    host.cmd({"cmd": "gold", "set": 5000})
    os.environ["MT_RIG_LAG"] = "0.3,0,0"
    try:
        session.connect()
    finally:
        del os.environ["MT_RIG_LAG"]
    until(lambda: "Henrietta" in animals(guest), "the guest has the host's hen", 30)
    animals_ready(session.all)
    until(lambda: purse(guest) == purse(host) == 5000, "one purse", 10)
    time.sleep(2)
    hen = animals(host)["Henrietta"]["idx"]
    guest.cmd({"cmd": "animal_sell", "idx": hen})
    host.cmd({"cmd": "animal_sell", "idx": hen})
    worth = purse(host) - 5000
    assert worth > 0
    time.sleep(5)
    for g in session.all:
        expect_equal(purse(g), 5000 + worth, f"{g.name}'s purse: paid once")
        expect_equal(animals(g), {}, "and the hen is gone")
