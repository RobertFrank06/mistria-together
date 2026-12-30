"""The Narrows secret chest (obj_narrows_cave_chest) is written by each game
when the room starts, and holds what the player's own count (`SECRET_NARROWS`,
saved with the player) has not given yet: each player loots it once. Opening
it drops the loot as loose items (the players here stand close enough to take
them at once). The farmhand opens the chest and gets the Ocarina Sprite
Statue; the host must be able to open its own chest and get one too, and
neither gets a second (docs/MECHANICS.md, "Secret area chests").

Fixed: before, the opened chest is sent like a mine chest (one chest, one
opener, `mine_chest_shared`), so the farmhand's opening closes the host's
chest too. The host can open it again only after leaving the room and
coming back, and then gets nothing (run the other way round, the farmhand
got one essence stone and no statue). What has to be done is in TODO.md
section 1 (done)."""
import time

from gametest import Skip, expect, expect_equal, until

NAME = "secret_chest_personal"
TAGS = ("items", "sync")
PLAYERS = 2
ROOM = "narrows_secret"
CHEST = "treasure_chest_secret"
STATUE = "ocarina_sprite_statue"


def chest(g):
    for o in g.cmd({"cmd": "find"})["objects"]:
        if o["name"] == CHEST:
            return o["x"], o["y"]
    return None


def statues(g):
    return g.cmd({"cmd": "inv_count", "item": STATUE})["count"]


def enter(g, room, x, y):
    g.cmd({"cmd": "tp", "room": room, "x": x, "y": y})
    g.wait(lambda s: s.get("room_name") == room and not s.get("traveling"), f"{g.name} in {room}", 40)


def run(session):
    session.connect()
    host, guest = session.host, session.guests[0]
    for g in session.all:
        enter(g, ROOM, 200, 200)
    time.sleep(2)
    c = chest(guest)
    if c is None:
        raise Skip(f"no {CHEST} in {ROOM} for the farmhand: nothing was tested")
    x, y = c
    use = lambda g, go=False: g.cmd({"cmd": "use", "x": x, "y": y, "go": go})
    expect(chest(host) == c, f"the host's game has the same chest ({chest(host)} vs {c})")
    expect(use(host)["ready"] and use(guest)["ready"], "both can open the chest")

    # Loose items are anyone's to take: the host stands out of reach until then.
    host.cmd({"cmd": "pos", "x": 80, "y": 200})
    expect(use(guest, True)["used"], "the farmhand opens the chest")
    until(lambda: statues(guest) == 1, "the farmhand to get the statue", 20)
    time.sleep(2)
    expect_equal(statues(host), 0, "the host did not get the farmhand's statue")
    host.cmd({"cmd": "pos", "x": 200, "y": 200})
    same_visit = use(host)
    print(f"    host's chest after the farmhand opened theirs: {same_visit}")
    # The farmhand leaves, so it cannot pick up the host's loot (loose items
    # are anyone's to take).
    enter(guest, "narrows", 400, 400)
    if not same_visit["ready"]:
        print("    gap: the host's chest closed with the farmhand's; leaving and coming back")
        enter(host, "narrows", 400, 400)
        enter(host, ROOM, 200, 200)
        time.sleep(2)
    # The host stands by the farmhand's loot and picks the crafting scroll up:
    # the game's "use this scroll" popup is pressed away as a player would.
    for _ in range(5):
        time.sleep(1)
        if not host.cmd({"cmd": "popup_close"}).get("closed"):
            break
    expect(use(host)["ready"], f"the host can open its own chest ({use(host)})")
    expect(use(host, True)["used"], "the host opens its chest")
    try:
        until(lambda: statues(host) == 1, "the host to get its own statue", 20)
    finally:
        print(f"    statues: host {statues(host)}, farmhand {statues(guest)}; loose in the host's room: {host.cmd({'cmd': 'items_near'})['items']}")
    time.sleep(2)
    expect_equal((statues(host), statues(guest)), (1, 1), "one statue each, no second one")
    expect(same_visit["ready"], f"the host could open its chest in the same visit ({same_visit})")
