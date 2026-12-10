"""Y2: a guest's animal move goes to the host, which passes it on: a second guest
sees it too."""
from gametest import animals_ready, expect, until

NAME = "animal_move_three_players"
TAGS = ("progress",)
PLAYERS = 3
SETUP = "farm"


def run(session):
    host, g1, g2 = session.host, session.guests[0], session.guests[1]
    host.cmd({"cmd": "animal_add"})
    host.cmd({"cmd": "animal_add"})
    session.connect()
    for g in (g1, g2):
        until(lambda g=g: g.cmd({"cmd": "daycare_count"})["coops"] == 2, f"{g.name} has both chickens", 30)
    animals_ready(session.all)
    moved = g1.cmd({"cmd": "animal_move"})
    expect(moved["to"] is not None, f"the first guest moved a chicken ({moved})")
    until(lambda: host.cmd({"cmd": "animal_where", "idx": moved["idx"]})["where"] == moved["to"],
          "the host's chicken moved", 15)
    until(lambda: g2.cmd({"cmd": "animal_where", "idx": moved["idx"]})["where"] == moved["to"],
          "the second guest's chicken moved too", 15)
