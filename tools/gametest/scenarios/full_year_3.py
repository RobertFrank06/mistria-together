"""Autumn and winter: planting, its end, and the days with a festival or its announcement (see _full.py)."""
from gametest.scenarios._full import TAGS, seasons  # noqa: F401

NAME = "full_year_3"
PLAYERS = 2
SETUP = "farm"


def run(session):
    seasons(session, [(83, "wheat"), (89, None), (92, None), (111, None)])
