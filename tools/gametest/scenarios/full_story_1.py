"""The story from the first day to the bridge (see _full.py)."""
from gametest.scenarios._full import TAGS, chapter  # noqa: F401

NAME = "full_story_1"
PLAYERS = 2
SETUP = "farm"
STEPS = [
    "farm_introduction", "adeline_quest_board", ("greet_the_townsfolk",),
    ("do_a_bro_a_favor", "do_a_bro_a_favor"), ("stinky_stamina_potion", "stinky_stamina_potion"),
    ("museum_donation_wanted", "museum_donation_wanted"), ("cop_some_ore", "cop_some_ore"),
    ("somethings_bugging_me", "somethings_bugging_me"), ("crafting_tutorial", "crafting_tutorial"),
    ("repair_the_mill", "repair_the_mill_pt_1", "repair_the_mill_pt_2"), ("jos_cooking_class", "jos_cooking_class"),
    ("tea_with_hayden", "tea_with_hayden"), "the_unusual_tree_pt_1", "*the_unusual_tree_pt_2",
    ("unlocking_the_mines_pt_1", "unlocking_the_mines_pt_1"), ("unlocking_the_mines_pt_2", "unlocking_the_mines_pt_2"),
    ("repair_the_bridge", "repair_the_bridge_pt_1", "repair_the_bridge_pt_2"),
    ("friday_at_the_sleeping_dragon_inn",), ("greet_the_vendors",), ("gossip_for_elsie",),
]


def run(session):
    chapter(session, STEPS)
