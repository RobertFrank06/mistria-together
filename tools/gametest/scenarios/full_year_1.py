"""Spring into summer: planting, its end, and the days with a festival or its announcement (see _full.py)."""
from gametest.scenarios._full import TAGS, seasons  # noqa: F401

NAME = "full_year_1"
PLAYERS = 2
SETUP = "farm"


def run(session):
    seasons(session, [(12, "turnip"), (15, "potato"), (27, "tulip"), (40, "tomato")])
