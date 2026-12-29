"""The reward chest of a mine fight. A blow on it while it is locked must not replace
it in the other player's game: the closing scene opens that very object."""

from gametest import Skip, expect, until
from gametest.scenarios._arena import GAMES, arena, cleared, click, play_through, to_fight

NAME = "mine_arena_chest"
TAGS = ("mines",)
PLAYERS = 2


def run(session):
    session.connect()
    host, guest = session.host, session.guests[0]
    GAMES[:] = session.all
    print(f"    clock at the start: host {host.cmd({'cmd': 'clock'})['clk']}, farmhand {session.guests[0].cmd({'cmd': 'clock'})['clk']}")
    host.cmd({"cmd": "mines", "on": True})
    for g in session.all:
        g.wait(lambda s: (s.get("progress") or {}).get("mines"), "mines setting known", 20)
    until(lambda: guest.cmd({"cmd": "mine_info"})["known"], "the farmhand to know the day's floors", 20)
    # The game picks at most one enemy floor a day, and on some days none:
    # remake the host's list (the game's own create_dungeon_itinerary) until
    # it has one, and wait for the farmhand to have that list.
    e = host.cmd({"cmd": "mine_remake", "enemy": True})["enemy"]
    if e > 0:
        # The whole list: the one from before can have an enemy floor too, elsewhere.
        until(lambda: guest.cmd({"cmd": "mine_info"})["kinds"] == host.cmd({"cmd": "mine_info"})["kinds"], "the farmhand to have the new list", 20)
    kinds = host.cmd({"cmd": "mine_info"})["kinds"]
    floors = [i for i, k in enumerate(kinds) if k == "enemy" and i > 0]
    print(f"    enemy floors today: {floors[:8]} of {len(kinds)}")
    if not floors:
        raise Skip("no enemy floor in today's mines: nothing was tested")
    f = floors[0]
    for g in session.all:
        g.cmd({"cmd": "mine", "floor": f})
    for g in session.all:
        g.wait(lambda s: s.get("loc") == f"dng:{f}", f"{g.name} on floor {f}", 90)
    # Play the fight's opening lines to their end in both games.
    for g in session.all:
        to_fight(g)
    a_h, a_g = arena(host), arena(guest)
    print(f"    host {a_h}, farmhand {a_g}")
    expect(a_h["kind"] == "enemy" and a_g["kind"] == "enemy", "both are on the enemy floor")
    expect(a_h["state"] == "fighting" and a_g["state"] == "fighting", "each game runs its fight")

    host.cmd({"cmd": "arena", "hit_chest": True})
    until(lambda: arena(guest)["chest_hp"] == arena(host)["chest_hp"], "the blow to reach the farmhand", 20)
    expect(arena(guest)["chest_live"], "the farmhand's scene still has its chest")
    for g in session.all:
        until(lambda g=g: cleared(g), f"{g.name}'s fight to end", 40)
    for g in session.all:
        play_through(g)
    for g in session.all:
        until(lambda g=g: not arena(g)["scene"] or click(g, 1), f"{g.name}'s closing scene to end", 40)
        expect(not g.state().get("tick_errors"), f"{g.name}: no errors")
