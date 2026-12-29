"""Mine floors, chests, rocks and monsters: these scenarios one after the other on one farm (see _full.py)."""
from gametest.scenarios._full import TAGS, mechanics  # noqa: F401

NAME = "full_do_mines"
PLAYERS = 2
SETUP = "farm"
PARTS = [
    "mine_same_floor", "mine_rock_shared", "mine_chest_shared", "mine_different_floors", "monsters_shared",
]


def run(session):
    mechanics(session, PARTS)
