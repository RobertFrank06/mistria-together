"""One player has the sell or the daycare menu open while the other sells an animal in
it: the menu closes, or its Yes would sell an animal that is gone (the game crashed)."""
import time

from gametest import expect, until
from gametest.scenarios.animal_products import night

NAME = "animal_sold_menu_open"
TAGS = ("animals", "menu")
PLAYERS = 2
SETUP = "farm"


def run(session):
    session.connect()
    host, guest = session.all
    host.cmd({"cmd": "animal_add"})
    host.cmd({"cmd": "animal_rooster"})
    night(session)
    until(lambda: guest.cmd({"cmd": "animals"})["count"] == 2, "the farmhand to have both animals", 30)
    time.sleep(2)
    for menu, seller, other in (("sell", host, guest), ("daycare", guest, host)):
        expect(other.cmd({"cmd": "shop_menu", "open": menu})[menu], f"the {menu} menu is open")
        time.sleep(1)
        idx = seller.cmd({"cmd": "animal_list"})["list"][0]["idx"]
        seller.cmd({"cmd": "animal_sell", "idx": idx})
        until(lambda: idx not in [a["idx"] for a in other.cmd({"cmd": "animal_list"})["list"]], "the sale to arrive", 10)
        until(lambda: not other.cmd({"cmd": "shop_menu"})[menu], f"the {menu} menu to close", 5)
        other.wait(lambda s: s.get("frame", 0) > 0, "the game to go on", 5)
