"""Things dropped, thrown, picked up and hung up: these scenarios one after the other on one farm (see _full.py)."""
from gametest.scenarios._full import TAGS, mechanics  # noqa: F401

NAME = "full_do_items"
PLAYERS = 2
SETUP = "farm"
PARTS = [
    "items_drop_visible", "items_pickup_once", "items_no_duplicate", "items_bag_full", "thrown_to_friend",
    "items_taken_gone_for_host", "parked_pile_split", "items_bad_announce", "date_photo_item", "date_photo_chest",
]


def run(session):
    mechanics(session, PARTS)
