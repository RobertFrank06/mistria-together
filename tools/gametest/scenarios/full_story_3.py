"""The dragons' story: the seals, the priestess, the tablet, to its last scene, which ends
the day (see _full.py)."""
from gametest.scenarios._full import TAGS, chapter  # noqa: F401

NAME = "full_story_3"
PLAYERS = 2
SETUP = "farm"
STEPS = [
    "water_seal", ("the_water_tablet", "translating_the_water_tablet", "break_water_seal"), "post_water_seal",
    "earth_seal", ("the_earth_tablet", "translating_the_earth_tablet", "break_earth_seal"), "post_earth_seal",
    "fire_seal", ("the_fire_tablet", "translating_the_fire_tablet"),
    ("procuring_the_sealing_scroll", None, "procuring_the_sealing_scroll"),
    "delivering_the_sealing_scroll", ("delivering_the_sealing_scroll",),
    ("breaking_the_fire_seal", "break_fire_seal"), "caldarus_recovery",
    "priestess_quarters_pt_1", "priestess_quarters_pt_2", "unlock_pq_ne", ("find_the_magic_key",),
    "break_ruins_seal_pt_1", ("creating_the_void_mass",), "break_ruins_seal_pt_2",
    ("breaking_the_ruins_seal", "break_ruins_seal_pt_3"),
    "dragon_tablet_pt_1", "dragon_tablet_pt_2", "dragon_tablet_pt_3", ("the_dragonsworn_tablet",), ("breaking_the_final_seal",),
]


def run(session):
    chapter(session, STEPS)
