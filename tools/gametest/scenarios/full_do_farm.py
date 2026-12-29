"""Soil, crops, trees, machines, spells and bombs on the farm: these scenarios one after the other on one farm (see _full.py)."""
from gametest.scenarios._full import TAGS, mechanics  # noqa: F401

NAME = "full_do_farm"
PLAYERS = 2
SETUP = "farm"
PARTS = [
    "growth_spell_shared", "bomb_shared", "live_changes", "live_place_refused", "tree_corner_grass",
    "apiary_shared", "factory_collect_farmhand", "fish_trap_once",
]


def run(session):
    mechanics(session, PARTS)
