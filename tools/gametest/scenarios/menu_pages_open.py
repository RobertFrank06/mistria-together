"""Every menu page opens without an error, in the world and at the title, and
the Settings entries work. (A missing runtime function once made Settings throw
and no scenario noticed: the compile gate cannot see that.)"""
import time

from gametest import expect, expect_equal

NAME = "menu_pages_open"
TAGS = ("menu",)
QUICK = True
PLAYERS = 2
MODES = ["new", "title"]

HOST_PAGES = ["open", "more", "connections", "friends", "settings", "options", "wallet_confirm", "type", "disconnect_confirm"]
TITLE_PAGES = ["more", "connections", "friends", "settings", "type"]


def run(session):
    host, guest = session.host, session.guests[0]
    host.cmd({"cmd": "menu", "action": "host"})
    host.wait(lambda s: s.get("online"), "host online", 40)
    # Each command raises if the menu function throws.
    for page in HOST_PAGES:
        host.cmd({"cmd": "menu", "action": page})
        time.sleep(0.7)
    expect(True, "every page opens in the world")
    for page in TITLE_PAGES:
        guest.cmd({"cmd": "menu", "action": page})
        time.sleep(0.7)
    expect(True, "every page opens at the title screen")
    # The Settings entries.
    seen = [guest.cmd({"cmd": "menu", "action": "smoothing"})["frames"] for _ in range(7)]
    expect_equal(seen, [10, 15, 20, 30, 4, 7, 10], f"smoothing steps through a fixed list ({seen})")
    guest.cmd({"cmd": "menu", "action": "toggle_hud"})
    guest.cmd({"cmd": "menu", "action": "toggle_hud"})
    guest.cmd({"cmd": "menu", "action": "toggle_names"})
    guest.cmd({"cmd": "menu", "action": "toggle_names"})
    guest.cmd({"cmd": "menu", "action": "password", "value": ""})
    expect(True, "the Settings toggles and password entry work")
