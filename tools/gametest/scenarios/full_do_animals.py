"""Buildings, animals and the daycare: these scenarios one after the other on one farm (see _full.py)."""
from gametest.scenarios._full import TAGS, mechanics  # noqa: F401

NAME = "full_do_animals"
PLAYERS = 2
SETUP = "farm"
PARTS = ["animals_care", "animal_trade_guest", "building_guest_build", "feeder_one_at_a_time"]


def run(session):
    session.host.cmd({"cmd": "animal_add"})
    mechanics(session, PARTS)
