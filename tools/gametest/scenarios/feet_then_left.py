"""What does not fit in the bag falls at the player's feet and is theirs for 3 seconds.
Who leaves before that leaves it for everyone (found by week_together: only the game
of the one who left it still had it)."""
from gametest import expect_equal, settle, until
from gametest.scenarios._ground import kinds

NAME = "feet_then_left"
TAGS = ("items",)
PLAYERS = 2
FPS = 60
SETUP = "farm"


def run(session):
    session.connect()
    for g, other, item in ((session.guests[0], session.host, "watering_can_gold"), (session.host, session.guests[0], "axe_gold")):
        s = g.state()
        # Not where it falls: it would be picked up.
        other.cmd({"cmd": "tp", "room": "farm", "x": s["x"], "y": s["y"] + 64})
        settle(other)
        before = kinds(other)
        g.cmd({"cmd": "bag_fill", "free": 0})
        g.cmd({"cmd": "give", "item": item})
        until(lambda: item in kinds(g), f"it to lie at the feet of {g.name}", 5)
        g.cmd({"cmd": "tp", "room": "player_home", "x": 200, "y": 200})
        g.wait(lambda t: t.get("room_name") == "player_home", "in the house", 40)
        until(lambda: item in kinds(other), f"it to lie there for {other.name}", 6)
        g.cmd({"cmd": "tp", "room": "farm", "x": s["x"] + 80, "y": s["y"]})
        g.wait(lambda t: t.get("room_name") == "farm", "back", 40)
        settle(g)
        until(lambda: kinds(g) == kinds(other), "the same items for both", 6)
        expect_equal(kinds(other).count(item), before.count(item) + 1, "one of it, not two")
