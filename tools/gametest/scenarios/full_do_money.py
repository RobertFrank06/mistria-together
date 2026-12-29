"""Money kept apart: shipping, spending and who is away: these scenarios one after the other on one farm (see _full.py)."""
from gametest.scenarios._full import TAGS, mechanics  # noqa: F401

NAME = "full_do_money"
PLAYERS = 2
SETUP = "farm"
HOSTING = {"wallet": "separate"}
PARTS = [
    "unit_pure_logic", "money_bin_split", "wallet_conservation", "wallet_rejoin",
]


def run(session):
    mechanics(session, PARTS)
