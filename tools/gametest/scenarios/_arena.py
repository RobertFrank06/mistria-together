"""Playing through the fight of an enemy floor."""
import time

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
