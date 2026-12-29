"""The other players stand on the game's map with their names, wherever they are, and
move there while it is open."""
from gametest import expect, until

NAME = "map_players"
TAGS = ("menu", "smoke")
PLAYERS = 2
SETUP = "farm"


def seen(g, page):
    m = g.cmd({"cmd": "map", "page": page})
    until(lambda: g.cmd({"cmd": "map"})["page"] == page, f"the page of {page}", 5)
    return [p["name"] for p in g.cmd({"cmd": "map"})["here"]] if m["open"] else []


def place(g, room, x, y):
    g.cmd({"cmd": "tp", "room": room, "x": x, "y": y})
    g.wait(lambda s: s.get("room_name") == room and not s.get("traveling"), f"in {room}", 30)


def run(session):
    session.connect()
    host, guest = session.host, session.guests[0]
    host.cmd({"cmd": "key", "key": "Map", "frames": 2})
    until(lambda: host.cmd({"cmd": "map"})["open"], "the map to open", 10)
    until(lambda: seen(host, "farm") == ["Guest1"], "the farmhand on the farm's page", 10)
    expect(seen(host, "town") == [], "and not on the town's")

    # The map stays open while the farmhand goes places.
    place(guest, "town", 1000, 1300)
    until(lambda: seen(host, "town") == ["Guest1"], "the farmhand in town", 10)
    first = host.cmd({"cmd": "map"})["here"][0]["hub"]
    guest.cmd({"cmd": "pos", "x": 300, "y": 500})
    until(lambda: host.cmd({"cmd": "map"})["here"][0]["hub"] != first, "it to move across the town", 10)
    place(guest, "inn", 200, 200)
    until(lambda: seen(host, "town") == ["Guest1"], "the farmhand at the inn, in town", 10)
    expect(seen(host, "farm") == [], "no longer on the farm")
    guest.cmd({"cmd": "mine", "floor": 3})
    guest.wait(lambda s: str(s.get("loc", "")).startswith("dng:"), "on a mine floor", 40)
    until(lambda: seen(host, "narrows") == ["Guest1"], "the farmhand at the way into the mines", 10)
    expect(seen(host, "town") == [], "and no longer in town")

    guest.cmd({"cmd": "session_off"})
    until(lambda: host.cmd({"cmd": "map"})["here"] == [], "nobody on the map once it left", 15)
