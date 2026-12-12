"""A player carrying an animal: the game draws it with a callback only the
carrier's game has, so the others saw empty hands. The carrier's `ps` now
carries the animal's own sprite as the held sprite (`mt_players_local_state`)
(docs/MECHANICS.md, "Carrying an animal")."""
import time

from gametest import expect, until
from gametest.scenarios.animal_products import night

NAME = "held_animal_seen"
TAGS = ("animals", "sync")
PLAYERS = 2
SETUP = "farm"


def run(session):
    session.connect()
    host, guest = session.host, session.guests[0]
    host.cmd({"cmd": "animal_add"})
    night(session)
    dyn = host.cmd({"cmd": "coops"})["dyns"][0]
    host.cmd({"cmd": "tp", "room": "small_coop", "dyn": dyn, "x": 100, "y": 100})
    guest.cmd({"cmd": "tp", "room": "small_coop", "dyn": dyn, "x": 100, "y": 100})
    for g in (host, guest):
        g.wait(lambda s: s.get("room_name") == "small_coop" and not s.get("traveling"), f"{g.name} in the coop", 40)
    time.sleep(3)
    h = host.cmd({"cmd": "animal_hold"})
    expect(h["held"], f"the host picked the chicken up ({h})")

    def seen():
        peers = guest.state().get("peers", [])
        g = peers[0].get("ghost") if peers else None
        return g["held"] if g else ""

    until(lambda: seen() != "", "the farmhand to see something in the host's hands", 15)
    print(f"    the farmhand sees the host holding: {seen()}")
