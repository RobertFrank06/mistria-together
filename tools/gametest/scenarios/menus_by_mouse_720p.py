"""menus_by_mouse where the menus have the least room: 1280x720 and 2560x1440 give
them 427x240 of their pixels (1920x1080 gives 480x270), and so does 854x480."""
from gametest.scenarios.menus_by_mouse import MODES, PLAYERS, TAGS, run  # noqa: F401

NAME = "menus_by_mouse_720p"
SIZE = "854x480"
FRESH = True
