"""Both players enter every place there is, and every tenth mine floor (see _full.py)."""
import time

from gametest import Failure, cmd_all, expect, expect_same_world, settle, until
from gametest.scenarios._full import TAGS, free, go  # noqa: F401

NAME = "full_places"
PLAYERS = 2
SETUP = "farm"
PLACES = """town bathhouse bathhouse_bedroom bathhouse_change_room bathhouse_bath bell_tower_f1 bell_tower_f2 caldarus_house
eastern_road deep_woods dragonsworn_glade narrows player_home summit western_ruins seridias_house seridias_house_back beach
terithias_house landens_house_f1 landens_house_f2 haydens_farm haydens_house mines_entry abandoned_mines abandoned_pit
blacksmith_store blacksmith_room_left blacksmith_room_right general_store_store general_store_home inn inn_east_room
jo_and_hemlocks_room lucs_room maples_room reinas_room balors_room celines_room clinic_f1 clinic_f2 clinic_b1
manor_house_entry adelines_office eilands_office manor_house_dining_room eilands_bedroom adelines_bedroom elsies_bedroom
errols_bedroom museum_entry museum_wing_archaeology museum_wing_insect museum_wing_fish museum_wing_flora mill
haydens_bedroom holt_and_noras_bedroom dells_bedroom narrows_secret beach_secret farm""".split()

# A new farm has soil under the wild plants here, which the game never draws nor saves:
# it is gone after any load, as it is for a farmhand.
WILD_SOIL = ("deep_woods", "dragonsworn_glade")


def things(games, room):
    """What stands here, but for the secret chests, which are each player's own."""
    skip = ("treasure_chest_secret@", "soil@") if room in WILD_SOIL else ("treasure_chest_secret@",)
    return [sorted(line for line in d["lines"] if not line.startswith(skip))
            for d in cmd_all(games, {"cmd": "digest", "scope": "grid"})]


def alike(games, room):
    host, guest = things(games, room)
    return host == guest


def run(session):
    session.connect()
    free(session.all)
    bad = []
    for i, room in enumerate(PLACES):
        for g in session.all:
            g.cmd({"cmd": "tp", "room": room, "x": 200, "y": 200, "aside": True})
        try:
            for g in session.all:
                g.wait(lambda s: s.get("room_name") == room, f"{g.name} in {room}", 20)
            free(session.all, 20, quiet=0.1)
            until(lambda: alike(session.all, room), f"{room} to be the same", 6)
        except Failure as e:
            if any(g.proc.poll() is not None for g in session.all):
                raise
            print(f"    in {room}: {e}")
            bad.append((room, str(e)[:200]))
    for floor in range(0, 100, 11):
        go(session.all, "farm", 800, 800)       # out of the mines between two floors
        for g in session.all:
            g.cmd({"cmd": "arena", "heal": True})
            g.cmd({"cmd": "mine", "floor": floor})
        try:
            for g in session.all:
                g.wait(lambda s: str(s.get("loc", "")).startswith("dng:"), f"{g.name} on floor {floor}", 40)
                settle(g, 40)
            expect_same_world(session.all, "grid", timeout=8)
        except Failure as e:
            if any(g.proc.poll() is not None for g in session.all):
                raise
            bad.append((floor, str(e)[:200]))
        time.sleep(0.2)
    expect(not bad, f"every place is the same for both ({bad})")
