"""Enemy floors (DungeonImpl.Enemy): entering one starts a fight; the ladder
and a locked chest open once no monster is left (Game.gml, the `arena_end`
scene). The monsters are the same in both games and a kill counts for both (`mk`),
but this scenario clears each game's monsters with the dev `arena clear`,
which does not send kills: the host clearing its monsters must not finish
the farmhand's fight or leave the farmhand stuck, the farmhand finishes by
clearing theirs, and the floor's objects (the chest included) stay the same
in both games (docs/MECHANICS.md, "Mine floor kinds").

Was failing about half the time: each game wrote the floor's reward chest
itself with an unseeded `choose(TreasureChestGold, TreasureChestSilver)`
(DungeonRunner.gml:175), so the two games could have different chests at the
same spot; the mod now keeps the random numbers seeded until it is written."""
import time

from gametest import Skip, expect, expect_same_world, settle, until

NAME = "mine_enemy_floor"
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

    # Clear on every poll: monsters may come in more than one wave.
    until(lambda: cleared(host), "the host's fight to end", 40)
    click(host, 4)
    # The farmhand's game must be running (not paused by a popup) for this
    # to mean anything.
    for _ in range(10):
        if "popup" not in arena(guest):
            break
        guest.cmd({"cmd": "popup_close"})
        time.sleep(0.3)
    # Keep polling (and so healing) while the monsters attack: an unpolled
    # pause let them kill the farmhand (the "dying" scene, then the clinic).
    for _ in range(7):
        arena(guest)
        time.sleep(0.3)
    # A drop picked up meanwhile opens a "new item" popup that pauses the
    # farmhand's game: close such popups until it runs again, as a player would.
    for _ in range(20):
        a = arena(guest)
        if "popup" not in a and a["pause"] == 0:
            break
        if "popup" in a:
            guest.cmd({"cmd": "popup_close"})
        time.sleep(0.5)
    g = arena(guest)
    print(f"    farmhand after the host's win: {g}; kills sent/received host {host.cmd({'cmd': 'mine_info'})['mk_sent']}/{host.cmd({'cmd': 'mine_info'})['mk_recv']}, farmhand {guest.cmd({'cmd': 'mine_info'})['mk_sent']}/{guest.cmd({'cmd': 'mine_info'})['mk_recv']}")
    expect(g["state"] == "fighting" and g["monsters"] > 0 and g["pause"] == 0,
           f"the host's win does not end the farmhand's fight ({g})")

    try:
        until(lambda: cleared(guest), "the farmhand's fight to end", 40)
    finally:
        print(f"    farmhand after clearing: {arena(guest)}, host {arena(host)}")
        print(f"    clock now: host {host.cmd({'cmd': 'clock'})['clk']}, farmhand {guest.cmd({'cmd': 'clock'})['clk']}")
    for g in session.all:
        play_through(g)
    for g in session.all:
        # A drop picked up on the way out can open a popup that pauses the
        # game: close it, as a player would, while waiting.
        end = time.time() + 40
        while time.time() < end:
            st = g.state()
            if st.get("in_world") and not st.get("paused") and not st.get("traveling"):
                break
            # A popup, or the closing scene's next line (it can start late).
            click(g, 1)
        settle(g, 10)
    expect_same_world(session.all, "grid", timeout=15)
