"""Museum, unlocks, town rank, quests, seals, hearts and villagers: these scenarios one after the other on one farm (see _full.py)."""
from gametest.scenarios._full import TAGS, mechanics  # noqa: F401

NAME = "full_do_progress"
PLAYERS = 2
SETUP = "farm"
PARTS = [
    "town_rank_shared", "progress_museum", "progress_mine_depth", "progress_unlock", "quest_box_shared", "quest_crossed",
    "seal_offered_together", "progress_heart_event_personal", "proposal_ring",
]


def run(session):
    mechanics(session, PARTS)
