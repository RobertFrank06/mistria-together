"""The farmhand has the Treasured perk (more mine chests) and Void Sight (void
rocks), the host has neither. A shared floor is still the same for both, and
the farmhand keeps its perk."""
from gametest import expect, expect_same_world
from gametest.scenarios._mines import enter

NAME = "mine_same_floor_perks"
TAGS = ("mines",)
PLAYERS = 2
SETUP = "farm"


def run(session):
    session.connect()
    guest = session.guests[0]
    guest.cmd({"cmd": "perk", "name": "treasured"})
    guest.cmd({"cmd": "scene_mark", "id": "break_ruins_seal_pt_1"})
    look = guest.cmd({"cmd": "mine_look"})
    expect(look["tr"] == 1 and look["vs"] == 1, f"the farmhand has both ({look})")
    for floor in (4, 8, 13, 17, 26, 34, 47, 55, 68, 77, 86, 94):
        enter(session, [floor, floor])
        expect_same_world(session.all, "grid", timeout=10)
        look = guest.cmd({"cmd": "mine_look"})
        expect(look["tr"] == 1 and look["vs"] == 1, f"the farmhand still has both after floor {floor}")
