"""A won mine fight stays won for that day: going down to the same floor again gives
the same room without the fight and its reward. Per player: the farmhand that has
not won yet still gets its fight."""
import time

from gametest import Skip, expect, until

NAME = "mine_arena_stays_won"
TAGS = ("mines",)
PLAYERS = 2


GAMES = []
SEEN = set()


def arena(g, **kw):
    # Every poll heals both players: they stand still while their monsters
    # attack, and a beaten player would leave the floor.
    for o in GAMES:
        if o is not g:
            o.cmd({"cmd": "arena", "heal": True})
    return g.cmd({"cmd": "arena", "heal": True, **kw})


def cleared(g):
    """Beat this game's monsters; close a popup that pauses the game (a new
    item's popup when a drop is picked up) as a player would."""
    a = arena(g, clear=True)
    if "popup" in a:
        g.cmd({"cmd": "popup_close"})
    # Once won, the game may already play the fight's closing scene, which
    # empties the arena state.
    return a["state"] == "finished" or (a["monsters"] == 0 and a["scene"])


def play_through(g, seconds=40):
    """Play this game's running scene lines and popups to their end."""
    end = time.time() + seconds
    while time.time() < end:
        a = arena(g)
        if not a["scene"] and "popup" not in a:
            return
        click(g, 1)


def to_fight(g, seconds=40):
    """Play the opening scene's lines and popups until this game is really
    fighting (the scene can start a moment after the floor is entered)."""
    end = time.time() + seconds
    while time.time() < end:
        a = arena(g)
        if a["kind"] == "enemy" and a["state"] == "fighting" and not a["scene"] and "popup" not in a and a["pause"] == 0:
            return
        click(g, 0.5)


def click(g, seconds):
    """Play through the fight's scene lines on `g` for a while."""
    end = time.time() + seconds
    while time.time() < end:
        a = arena(g)
        # The farmhand's first visit opens the game's "Tutorial: The Mines"
        # popup, which pauses its game until closed, as a player would.
        if "popup" in a or (a["scene"] and not g.cmd({"cmd": "textbox_next"})["open"]):
            if "popup" in a and a["popup"] not in SEEN:
                SEEN.add(a["popup"])
                print(f"    {g.name} popup closed: {a['popup'][:90]!r}")
            g.cmd({"cmd": "popup_close"})
        time.sleep(0.3)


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
