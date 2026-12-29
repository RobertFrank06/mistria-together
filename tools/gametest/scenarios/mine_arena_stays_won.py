"""A won mine fight stays won for that day: going down to the same floor again gives
the same room without the fight and its reward. Per player: the farmhand that has
not won yet still gets its fight."""
import time

from gametest import Skip, expect, until
from gametest.scenarios._arena import GAMES, arena, cleared, click, play_through, to_fight

NAME = "mine_arena_stays_won"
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

    until(lambda: cleared(host), "the host's fight to end", 40)
    play_through(host)
    until(lambda: not arena(host)["scene"] or click(host, 1), "the host's closing scene to end", 40)
    again(host, f)
    time.sleep(3)
    a = arena(host)
    print(f"    host, second visit: {a}")
    expect(a["kind"] == "standard" and a["state"] == "none" and not a["scene"], "the host's won floor has no second fight")
    expect(a["chest_hp"] == -1, "and no second reward")
    ladders = host.cmd({"cmd": "mine_info"})["ladders"]
    expect(ladders >= 1, f"the way down is there ({ladders})")
    again(guest, f)
    to_fight(guest)
    expect(arena(guest)["state"] == "fighting", "the farmhand, who has not won, still has its fight")
    for g in session.all:
        expect(not g.state().get("tick_errors"), f"{g.name}: no errors")


def again(g, f):
    """Up to another floor and down to `f` again, as a new trip."""
    g.cmd({"cmd": "mine", "floor": f - 1 if f > 1 else f + 1})
    g.wait(lambda s: s.get("loc") == f"dng:{f - 1 if f > 1 else f + 1}", f"{g.name} on another floor", 60)
    time.sleep(1)
    g.cmd({"cmd": "popup_close"})
    g.cmd({"cmd": "mine", "floor": f})
    g.wait(lambda s: s.get("loc") == f"dng:{f}", f"{g.name} on floor {f} again", 60)
