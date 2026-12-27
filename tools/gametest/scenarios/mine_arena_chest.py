"""The reward chest of a mine fight. A blow on it while it is locked must not replace
it in the other player's game: the closing scene opens that very object."""
import time

from gametest import Skip, expect, until

NAME = "mine_arena_chest"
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
