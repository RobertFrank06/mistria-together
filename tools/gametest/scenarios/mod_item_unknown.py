"""Players with different other mods: a content mod that adds items on one
side only can send ids the other game does not know (docs/MECHANICS.md,
"Other mods installed"). Played here without a second mod: the farmhand's
game sends its shipping bin the normal way with one item renamed to an id
no game knows, as a game with an item mod would. The host must stay online
(the game loads an unknown id as its "unknown" placeholder,
`string_to_item_id_or_unknown`). Then the host changes the bin: the bin
goes back to the farmhand, whose real item (here the turnip standing in for
the modded item) must not be replaced by the placeholder. Expected to fail
today: the item is lost for the player who has the mod."""
import time

from gametest import expect, until
from gametest.scenarios._wallet import bin_baselined

NAME = "mod_item_unknown"
TAGS = ("sync", "items")
PLAYERS = 2
SETUP = "farm"


def items(g):
    return g.cmd({"cmd": "bin_items"})["items"]


def run(session):
    session.connect()
    host, guest = session.host, session.guests[0]
    bin_baselined(session.all)   # the chest sync takes a baseline first
    guest.cmd({"cmd": "bin_put", "count": 1})
    until(lambda: "turnip" in items(host), "the host to see the farmhand's turnip in the bin", 20)
    r = guest.cmd({"cmd": "bin_send_modded"})
    expect(r["renamed"], "the farmhand sent its bin with an unknown item")
    until(lambda: "turnip" not in items(host), "the host to load the farmhand's bin", 20)
    h = items(host)
    print(f"    the host's bin holds {h}")
    expect(host.state().get("online"), "the host is still online")
    expect(guest.state().get("online"), "the farmhand is still online")
    host.cmd({"cmd": "bin_put", "count": 1})
    time.sleep(3)
    g = items(guest)
    print(f"    after the host adds a turnip, the farmhand's bin holds {g}")
    expect(guest.state().get("online"), "the farmhand is still online")
    expect(g.count("turnip") >= 2, "the farmhand's own item is still there, not the unknown placeholder")
