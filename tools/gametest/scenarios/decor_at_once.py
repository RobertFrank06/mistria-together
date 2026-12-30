"""Two players put up another wallpaper in the same room at the same moment, over a slow
connection: both rooms look the same afterwards."""
import os
import time

from gametest import animals_ready, expect_equal, until

NAME = "decor_at_once"
TAGS = ("progress",)
PLAYERS = 2


def run(session):
    os.environ["MT_RIG_LAG"] = "0.3,0,0"
    try:
        session.connect()
    finally:
        del os.environ["MT_RIG_LAG"]
    host, guest = session.all
    animals_ready(session.all)
    look = lambda g: g.cmd({"cmd": "decor"})["wallpaper"]
    first = look(host)
    guest.cmd({"cmd": "decor", "use": True})
    host.cmd({"cmd": "decor", "use": True})
    host.cmd({"cmd": "decor", "use": True})
    until(lambda: look(host) != first and look(guest) == look(host), "the same wallpaper for both", 8)
    time.sleep(2)
    expect_equal(look(guest), look(host), "and it stays so")
