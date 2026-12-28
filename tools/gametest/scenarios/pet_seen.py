"""The pet is the host's, and the farmhand sees it beside the host: the host's
pose carries the pet's position and sprite (`px` `py` `ps` `pi`), which the
farmhand's game draws (it has no pet object of its own; MECHANICS.md, Pet)."""
from gametest import FARM_ROOM, FARM_X, FARM_Y, expect, settle, teleport, until
from gametest.scenarios._night import cal, finish_night, go_home

NAME = "pet_seen"
TAGS = ("progress", "farmhand")
PLAYERS = 2
SETUP = "farm"
C = {"cmd": "pet_monsters"}


def run(session):
    session.connect()
    host, guest = session.host, session.guests[0]
    host.cmd({"cmd": "scene_mark", "id": "pet_arrival"})
    go_home(session.all)
    c0 = cal(host)
    for g in session.all:
        g.cmd({"cmd": "bed", "action": "sleep"})
    finish_night(session.all, c0)
    for g in session.all:
        settle(g)
    # The pet starts the day in the house (the host wakes there).
    until(lambda: host.cmd(C)["pets"] > 0, "the host's pet to be out", 30)

    def seen():
        p = guest.state().get("peers", [])
        g = p[0].get("ghost") if p else None
        return (g or {}).get("pet", "")

    until(lambda: seen() != "", "the farmhand to see the host's pet", 15)
    print(f"    the farmhand sees the host's pet as {seen()}")
    expect(guest.cmd(C)["pets"] == 0, "the farmhand's own game still has no pet object")
    # And can pet it: the host's game does it, so it counts for the pet.
    expect(not host.cmd(C)["patted"], "nobody has petted it today")
    # (Not while the screen still fades in after waking up: the button is off then.)
    until(lambda: all(guest.cmd({"cmd": "pet_touch"})[k] for k in ("can", "found")), "the farmhand's button to find the pet", 10)
    until(lambda: host.cmd(C)["patted"], "the pet to be petted in the host's game", 10)
    # The coat is a palette: the host's pose names it (`pl` `pli`) and the farmhand's
    # copy is drawn through a game renderable that applies it.
    def ghost():
        p = guest.state().get("peers", [])
        return (p[0].get("ghost") if p else None) or {}

    until(lambda: ghost().get("petlut", "") != "", "the host's pose to name the pet's coat palette", 15)
    until(lambda: ghost().get("petr") is True, "the farmhand's copy of the pet to use the coat palette", 15)
    print(f"    the pet's coat palette: {ghost().get('petlut')}")
