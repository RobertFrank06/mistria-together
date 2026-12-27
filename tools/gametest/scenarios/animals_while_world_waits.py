"""A farmhand's game holds a new world back (it is at its summary, in a menu, in a
scene). What the others do with the animals meanwhile is there once it loads."""
import time

from gametest import animals_ready, expect, expect_equal, until

NAME = "animals_while_world_waits"
TAGS = ("progress", "animals")
PLAYERS = 3
SETUP = "farm"


def look(g):
    return sorted((a["idx"], a["pat"], a["hp"]) for a in g.cmd({"cmd": "animals"})["animals"])


def run(session):
    host, g1, g2 = session.host, session.guests[0], session.guests[1]
    host.cmd({"cmd": "animal_add"})
    host.cmd({"cmd": "animal_add"})
    session.connect()
    for g in (g1, g2):
        until(lambda g=g: g.cmd({"cmd": "daycare_count"})["coops"] == 2, f"{g.name} has both chickens", 30)
    animals_ready(session.all)
    time.sleep(6)       # a second world is only sent some seconds after the first
    snaps, applied = host.state()["sync"]["snaps"], g2.state()["sync"]["applied"]
    g2.cmd({"cmd": "hold_apply", "on": True})
    g2.cmd({"cmd": "resync"})
    host.wait(lambda s: s["sync"]["snaps"] > snaps, "the host to send the world again", 20)
    time.sleep(3)
    g1.cmd({"cmd": "animals", "pet": True})
    moved = g1.cmd({"cmd": "animal_move"})
    expect(moved["to"] is not None, f"the first farmhand moved a chicken ({moved})")
    until(lambda: look(host) == look(g1) and any(a[1] for a in look(host)), "the host to have the pets", 15)
    until(lambda: host.cmd({"cmd": "animal_where", "idx": moved["idx"]})["where"] == moved["to"], "and the move", 15)
    time.sleep(1)
    g2.cmd({"cmd": "hold_apply", "on": False})
    g2.wait(lambda s: s["sync"]["applied"] > applied, "the held world to be loaded", 30)
    time.sleep(3)
    expect_equal(look(g2), look(host), "the same pets and hearts for the second farmhand")
    expect_equal(g2.cmd({"cmd": "animal_where", "idx": moved["idx"]})["where"], moved["to"], "the chicken is where it was put")
    expect_equal(look(g1), look(host), "and for the first")
