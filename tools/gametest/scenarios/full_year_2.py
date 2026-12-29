"""Summer into autumn: planting, its end, and the days with a festival or its announcement (see _full.py)."""
from gametest.scenarios._full import TAGS, seasons  # noqa: F401

NAME = "full_year_2"
PLAYERS = 2
SETUP = "farm"


def run(session):
    seasons(session, [(54, "corn"), (55, "sunflower"), (61, "pumpkin"), (64, "onion")])
