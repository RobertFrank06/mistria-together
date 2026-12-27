"""The host drops an item on the farm and goes into its house, where the mod
takes over the game's parked copy. If then the only guest leaves, or the host
stops hosting, the item is still there when the host returns: exactly one."""
import time

from gametest import (FARM_ROOM, FARM_X, FARM_Y, expect, expect_equal, settle, teleport,
                      until, wait_arrived)

NAME = "items_survive_last_leave"
TAGS = ("items",)
PLAYERS = 2
SETUP = "farm"


def items(game):
    return game.cmd({"cmd": "items_near"})["items"]


def host_leaves_farm(host):
    teleport([host], "player_home", 100, 100)
    f0 = host.state()["frame"]
    # The mod looks for parked items once a second.
    host.wait(lambda s: s.get("frame", 0) >= f0 + 150, "the parked item to be adopted", 30)
    st = host.cmd({"cmd": "chest_state"})
    expect(st["meta"] >= 1, f"the host's list holds the item while it is away ({st})")


def host_returns(host):
    teleport([host], FARM_ROOM, FARM_X, FARM_Y)
    settle(host, 30)
    time.sleep(3)   # the restored items settle; a duplicate would show by now


def run(session):
    session.connect()
    host, guest = session.host, session.guests[0]
    host.cmd({"cmd": "drop"})
    until(lambda: any(i["gid"] for i in items(host)), "the dropped item to be tagged")
    expect_equal(len(items(host)), 1, "one item on the ground before leaving")

    # The only guest leaves while the host is away.
    host_leaves_farm(host)
    guest.cmd({"cmd": "session_off"})
    host.wait(lambda s: len(s.get("peers", [])) == 0, "guest gone", 20)
    host_returns(host)
    got = items(host)
    expect_equal(len(got), 1, f"exactly one item after the last guest left while the host was away ({got})")

    # The host stops hosting while away.
    guest.cmd({"cmd": "session_join", "addr": "127.0.0.1"})
    host.wait(lambda s: len(s.get("peers", [])) == 1, "the guest is back", 40)
    wait_arrived(guest, 30)
    host_leaves_farm(host)
    host.cmd({"cmd": "session_off"})
    host.wait(lambda s: not s.get("online"), "host stopped hosting", 20)
    host_returns(host)
    got = items(host)
    expect_equal(len(got), 1, f"exactly one item after the host stopped hosting while away ({got})")
