"""Seeing each other, the clock, menus and chat: these scenarios one after the other on one farm (see _full.py)."""
from gametest.scenarios._full import TAGS, mechanics  # noqa: F401

NAME = "full_do_players"
PLAYERS = 2
SETUP = "farm"
PARTS = [
    "chat_line", "tool_with_swing", "ghost_after_cast", "pet_seen", "clock_guest_menu", "clock_host_menu",
    "clock_host_pause", "clock_no_skip", "scene_hides_player", "fire_breath_shared",
    "wallet_shared_refused_spend",      # last: it ends the session
]


def run(session):
    mechanics(session, PARTS)
