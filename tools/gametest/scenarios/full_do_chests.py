"""Chests, tables and crafting from them: these scenarios one after the other on one farm (see _full.py)."""
from gametest.scenarios._full import TAGS, mechanics  # noqa: F401

NAME = "full_do_chests"
PLAYERS = 2
SETUP = "farm"
PARTS = [
    "craft_from_chest", "chest_lock", "chest_answer_late", "chest_change_far_room", "chest_update_no_drop",
    "storage_not_stale", "table_chest_watched", "table_chest_open_change",
]


def run(session):
    mechanics(session, PARTS)
