"""The town built up again, to its highest rank (see _full.py)."""
from gametest.scenarios._full import TAGS, chapter  # noqa: F401

NAME = "full_story_2"
PLAYERS = 2
SETUP = "farm"
STEPS = [
    ("replenishing_mistrias_food_reserves_1", "replenishing_mistrias_food_reserves_1"),
    ("repair_the_general_store", "repair_the_general_store_pt_1", "repair_the_general_store_pt_2"),
    ("repair_the_summit_stairs", "repair_the_summit_stairs"),
    ("repair_haydens_barn", "repair_haydens_barn_pt_1", "repair_haydens_barn_pt_2"),
    "*find_the_weathervane_setup", "find_the_weathervane", ("find_the_weathervane",),
    ("replenishing_mistrias_food_reserves_2", "replenishing_mistrias_food_reserves_2_pt_1", "replenishing_mistrias_food_reserves_2_pt_2"),
    ("repair_the_beach_bridge", "repair_the_beach_bridge_pt_1", "repair_the_beach_bridge_pt_2"),
    ("repair_the_inn", "repair_the_inn_pt_1", "repair_the_inn_pt_2"), "reveal_mistmare",
    ("stone_refinery", "stone_refinery_pt_1", "stone_refinery_pt_2"),
    ("upgrade_the_carpenters_shop", "upgrade_the_carpenters_shop_pt_1", "upgrade_the_carpenters_shop_pt_2"),
    ("upgrade_the_saturday_market", None, "upgrade_the_saturday_market"),
    ("lost_and_found", "lost_and_found"), ("apiaries_and_terrariums", "apiaries_and_terrariums"), "mistril_rank",
    ("upgrade_the_saturday_market_plaza", "upgrade_the_saturday_market_plaza"), ("meet_the_new_vendors",),
    ("repair_the_bell_tower", "repair_the_bell_tower_pt_1", "repair_the_bell_tower_pt_2"), ("complete_the_museum",),
]


def run(session):
    chapter(session, STEPS)
