"""Treasure rooms come from a player's own perk (Treasure Hunter): the game
swaps one floor of that player's run for the treasure room, under the same
floor number. With shared mines, the farmhand in their treasure room and the
host on the real floor of that number must not change each other's room."""
import time

from gametest import Failure, expect, settle, until

NAME = "mine_treasure_room"
TAGS = ("mines",)
PLAYERS = 2
SETUP = "farm"
FLOOR = 3
DEEP = 43     # has both kinds of side room


def run(session):
    session.connect()
    host, guest = session.host, session.guests[0]
    host.cmd({"cmd": "mines", "on": True})
    for g in session.all:
        g.wait(lambda s: (s.get("progress") or {}).get("mines"), "mines setting known", 20)
    time.sleep(1)
    host.cmd({"cmd": "mine", "floor": FLOOR})
    host.wait(lambda s: s.get("loc") == f"dng:{FLOOR}", "host on the floor", 90)
    settle(host, 30)
    time.sleep(1)
    h0 = host.cmd({"cmd": "room_here"})
    print(f"    host alone: {h0}")
    side = guest.cmd({"cmd": "mine_side", "floor": FLOOR})
    guest.wait(lambda s: str(s.get("loc", "")).startswith("dng:"), "farmhand in the mines", 90)
    settle(guest, 30)
    until(lambda: guest.cmd({"cmd": "room_here"})["side"], "the farmhand in the treasure room", 20, step=0.5)
    time.sleep(3)   # nothing of the host's floor must reach the treasure room
    g1, h1 = guest.cmd({"cmd": "room_here"}), host.cmd({"cmd": "room_here"})
    print(f"    farmhand {guest.state().get('loc')} {g1} ({side}); host {h1}")
    expect(g1["side"] and g1["room"] != h1["room"], "the farmhand is in a treasure room, the host on the floor")
    expect(h1["objects"] == h0["objects"], f"the host's floor keeps its objects ({h0['objects']} -> {h1['objects']})")
    g2 = guest.cmd({"cmd": "room_here"})
    expect(g2["objects"] == g1["objects"], f"the treasure room keeps its objects ({g1['objects']} -> {g2['objects']})")
    # The farmhand breaks something in the treasure room: the host's floor of
    # the same number must not lose an object at that spot.
    # Where both rooms have an object rooted at the same cell, the farmhand
    # takes theirs away: the host's must stay.
    hr = {tuple(r) for r in host.cmd({"cmd": "roots_here"})["roots"]}
    gr = {tuple(r) for r in guest.cmd({"cmd": "roots_here"})["roots"]}
    both = sorted(hr & gr)
    if not both:
        # The layouts are random: give the host's floor an object rooted where
        # one of the treasure room's is (sent as floor 3, not to the farmhand).
        for cell in sorted(gr):
            if not host.cmd({"cmd": "root_here", "x": cell[0], "y": cell[1]})["object"]:
                host.cmd({"cmd": "put", "x": cell[0], "y": cell[1], "object": "basic_wood_chest_light"})
                time.sleep(3)
                if host.cmd({"cmd": "root_here", "x": cell[0], "y": cell[1]})["object"]:
                    both = [cell]
                    break
        expect(guest.cmd({"cmd": "room_here"})["objects"] == g1["objects"],
               "the host's new object did not reach the treasure room")
    if not both:
        # No treasure-room cell takes an object on the host's floor (off its
        # grid or blocked): the farmhand puts one where the host's floor has
        # one instead. Its erase below must still leave the host's alone.
        for cell in sorted(hr):
            if not guest.cmd({"cmd": "root_here", "x": cell[0], "y": cell[1]})["object"]:
                guest.cmd({"cmd": "put", "x": cell[0], "y": cell[1], "object": "basic_wood_chest_light"})
                time.sleep(0.5)
                if guest.cmd({"cmd": "root_here", "x": cell[0], "y": cell[1]})["object"]:
                    both = [cell]
                    break
    print(f"    roots in both rooms: {len(both)} {both[:5]}")
    expect(both, "the two rooms share a cell to test")
    x, y = both[0]
    guest.cmd({"cmd": "erase", "x": x, "y": y})
    try:
        until(lambda: not guest.cmd({"cmd": "root_here", "x": x, "y": y})["object"], "the farmhand's erase", 10, step=0.3)
    except Failure:
        pass   # reported below
    time.sleep(3)   # the erase must not reach the host's floor
    gone_g = not guest.cmd({"cmd": "root_here", "x": x, "y": y})["object"]
    kept_h = host.cmd({"cmd": "root_here", "x": x, "y": y})["object"]
    print(f"    erased at {x},{y}: gone for the farmhand {gone_g}, kept on the host's floor {kept_h}")
    expect(gone_g, "the farmhand's object is gone")
    expect(kept_h, "the host's object on the real floor stays")
    g1_loc = guest.state()["loc"]
    # A ritual room that the host's perk put on the same floor is another room again.
    guest.cmd({"cmd": "mine_side", "floor": DEEP})
    host.cmd({"cmd": "mine_side", "floor": DEEP, "ritual": True})
    for g in session.all:
        until(lambda: g.cmd({"cmd": "room_here"})["side"] and g.state()["loc"] != g1_loc, f"{g.name} in its side room", 60, step=0.5)
        settle(g, 30)
    expect(host.state()["loc"] != guest.state()["loc"], "the ritual room and the treasure room are two places")
