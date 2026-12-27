"""The host's dropped item lies on the farm while the only guest leaves, the
host goes home, and the guest comes back: it still lies there, once. The same
after a night the host ended on the farm."""
import time

from gametest import FARM_ROOM, FARM_X, FARM_Y, expect_equal, settle, teleport, until
from gametest.scenarios._night import cal, finish_night, go_home

NAME = "items_kept_between_guests"
TAGS = ("items", "night")
PLAYERS = 2
SETUP = "farm"


def near(g):
    return g.cmd({"cmd": "items_near"})["items"]


def back_on_farm(host):
    teleport([host], FARM_ROOM, FARM_X, FARM_Y)
    settle(host, 30)
    time.sleep(4)
    return len(near(host))


def run(session):
    session.connect()
    host, guest = session.host, session.guests[0]
    host.cmd({"cmd": "drop"})
    until(lambda: near(host) and near(guest), "the item to lie there for both")
    time.sleep(2)
    guest.cmd({"cmd": "session_off"})
    host.wait(lambda s: len(s.get("peers", [])) == 0, "guest gone", 20)
    go_home([host])
    time.sleep(1)
    guest.cmd({"cmd": "session_join", "addr": "127.0.0.1"})
    guest.wait(lambda s: (s.get("sync") or {}).get("adopted"), "the guest is back", 60)
    time.sleep(2)
    expect_equal(back_on_farm(host), 1, "one item after the guest left and came back")

    go_home([guest])
    c0 = cal(host)
    guest.cmd({"cmd": "bed", "action": "sleep"})
    host.cmd({"cmd": "faint"})
    finish_night(session.all, c0)
    for _ in range(12):     # the game's words to a player who fainted
        host.cmd({"cmd": "textbox_next"})
        time.sleep(0.5)
    expect_equal(back_on_farm(host), 1, "one item after a night the host ended beside it")
