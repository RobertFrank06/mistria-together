"""Once-a-day objects in the shared house: the espresso machine and a
spouse's 10-heart gift (Adeline's planner, a `restoration` object) can be
used once a day by each player (`ARI.used_object_today`, Interact.gml:41,
:55, :95). The host places both; the farmhand uses each: the host must still
be able to use them the same day, and the objects must stay in both games
(docs/MECHANICS.md, "Spouse's 10-heart gifts as furniture", "Other special
objects")."""
from gametest import expect, teleport, until

NAME = "once_a_day_shared_object"
TAGS = ("sync",)
PLAYERS = 2
OBJECTS = ("espresso_machine", "adelines_lifetime_planner")


def use(g, x, y, go=False):
    return g.cmd({"cmd": "use", "x": x, "y": y, "go": go})


def run(session):
    session.connect()
    host, guest = session.host, session.guests[0]
    teleport(session.all, "player_home", 100, 100)
    spots = []
    for obj in OBJECTS:
        p = host.cmd({"cmd": "place_free", "object": obj})
        spots.append((obj, p["x"], p["y"]))
    for obj, x, y in spots:
        until(lambda: guest.cmd({"cmd": "object_at", "x": x, "y": y})["object"] == obj,
              f"the farmhand to have the {obj}", 15)
        expect(use(host, x, y)["ready"] and use(guest, x, y)["ready"], f"both can use the {obj}")
        u = use(guest, x, y, go=True)
        expect(u["used"] and not u["ready"], f"the farmhand used the {obj}, not again today ({u})")
        h = use(host, x, y)
        expect(h["ready"], f"the host can still use the {obj} today ({h})")
        h = use(host, x, y, go=True)
        expect(h["used"] and not h["ready"], f"the host used it too ({h})")
        for g in session.all:
            expect(g.cmd({"cmd": "object_at", "x": x, "y": y})["object"] == obj,
                   f"the {obj} is still there for {g.name}")
