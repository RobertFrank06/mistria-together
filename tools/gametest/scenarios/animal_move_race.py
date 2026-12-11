"""Y2: the host and a guest move the same animal at the same moment (the guest to
another building, the host to the daycare), so their moves cross. Afterwards both
games have it in the same place: the host decides, and the losing move is undone on
the mover. The host's incoming progress messages are held to make the moves cross."""
import time

from gametest import Failure, animals_ready, expect, until

NAME = "animal_move_race"
TAGS = ("progress",)
PLAYERS = 2
SETUP = "farm"


def run(session):
    host, guest = session.host, session.guests[0]
    host.cmd({"cmd": "animal_add"})
    host.cmd({"cmd": "animal_add"})
    session.connect()
    until(lambda: guest.cmd({"cmd": "daycare_count"})["coops"] == 2, "the guest has both chickens", 30)
    animals_ready(session.all)
    idx = host.cmd({"cmd": "daycare_count"})["first"]
    expect(idx is not None, "the host has a chicken to move")
    host.cmd({"cmd": "hold_progress", "on": True})
    moved = guest.cmd({"cmd": "animal_move", "idx": idx, "announce": True})
    expect(moved["to"] is not None, f"the guest moved the chicken ({moved})")
    time.sleep(2)
    host.cmd({"cmd": "daycare_send", "idx": idx, "announce": True})
    until(lambda: guest.cmd({"cmd": "animal_where", "idx": idx})["where"] == -1,
          "the host's move reached the guest", 15)
    released = host.cmd({"cmd": "hold_progress", "on": False})
    expect(released["released"] >= 1, f"the guest's crossing move reached the host ({released})")
    where = lambda game: game.cmd({"cmd": "animal_where", "idx": idx})["where"]
    try:
        until(lambda: where(host) is not None and where(host) == where(guest), "both to agree", 10, step=0.3)
    except Failure:
        pass   # reported below
    time.sleep(1)   # and stay so
    h = host.cmd({"cmd": "animal_where", "idx": idx})["where"]
    g = guest.cmd({"cmd": "animal_where", "idx": idx})["where"]
    expect(h is not None and h == g, f"the chicken is in the same place on both (host {h}, guest {g})")
    dc = [{k: v for k, v in game.cmd({"cmd": "daycare_count"}).items() if k != "first"} for game in (host, guest)]
    expect(dc[0] == dc[1], f"the daycare and the coops agree ({dc})")
