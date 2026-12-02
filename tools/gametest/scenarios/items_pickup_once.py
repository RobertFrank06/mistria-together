"""Two players take the same item in the same moment: exactly one gets it."""
import time

from gametest import expect, expect_equal, until

NAME = "items_pickup_once"
TAGS = ("items",)
QUICK = True
PLAYERS = 2
SETUP = "farm"


def run(session):
    session.connect()
    host, guest = session.host, session.guests[0]
    guest.cmd({"cmd": "drop"})
    until(lambda: any(i["gid"] for i in host.cmd({"cmd": "items_near"})["items"])
          and any(i["gid"] for i in guest.cmd({"cmd": "items_near"})["items"]),
          "the dropped item to be tagged on both machines")
    time.sleep(1)
    b = host.cmd({"cmd": "inv_count"})["count"], guest.cmd({"cmd": "inv_count"})["count"]
    host.cmd({"cmd": "pickup_nearest"})
    guest.cmd({"cmd": "pickup_nearest"})
    until(lambda: not host.cmd({"cmd": "items_near"})["items"] and not guest.cmd({"cmd": "items_near"})["items"],
          "the item to be gone on both machines")
    time.sleep(1)
    a = host.cmd({"cmd": "inv_count"})["count"], guest.cmd({"cmd": "inv_count"})["count"]
    expect_equal((a[0] - b[0]) + (a[1] - b[1]), 1, f"exactly one inventory gained the item ({b} -> {a})")
    expect(not host.cmd({"cmd": "items_near"})["items"] and not guest.cmd({"cmd": "items_near"})["items"],
           "the item is gone for both")
