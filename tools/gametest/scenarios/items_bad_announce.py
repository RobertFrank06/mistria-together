"""X7 (part): an item announcement the host cannot read is not stored and
replayed to everybody entering the room; a good one still is."""
import time

from gametest import expect, until

NAME = "items_bad_announce"
TAGS = ("items",)
PLAYERS = 2
SETUP = "farm"


def meta(g):
    return g.cmd({"cmd": "items_dbg"})["meta"]


def run(session):
    session.connect()
    host, guest = session.host, session.guests[0]
    time.sleep(1)
    m0 = meta(host)
    g = guest.cmd({"cmd": "items_dbg"})["g"]
    for gid, items in (("bad-1-1", [{}]), ("bad-1-2", "nope"), ("bad-1-3", [{"item_id": 5}])):
        guest.cmd({"cmd": "send_raw", "to": -2, "d": {"t": "id", "gid": gid, "g": g, "x": 800, "y": 800, "fx": 800, "fy": 800, "items": items}})
    time.sleep(3)
    expect(meta(host) == m0, f"the host stored none of the broken announcements ({m0} -> {meta(host)})")
    fields = ("animal_cosmetic", "auto_use", "cosmetic", "date_photo", "gold_to_gain", "infusion",
              "inner_item", "pet_cosmetic_set_name")
    good = [dict({f: None for f in fields}, item_id="turnip")]
    guest.cmd({"cmd": "send_raw", "to": -2, "d": {"t": "id", "gid": "ok-1-1", "g": g, "x": 800, "y": 800, "fx": 800, "fy": 800, "items": good}})
    until(lambda: meta(host) == m0 + 1, "the host stores a good announcement", 10)
    # An item the other game cannot make: left half made it stopped that game.
    broken = [dict({f: None for f in fields}, item_id="cosmetic")]
    guest.cmd({"cmd": "send_raw", "to": -2, "d": {"t": "id", "gid": "bad-1-4", "g": g, "x": 820, "y": 800, "fx": 820, "fy": 800, "items": broken}})
    time.sleep(2)
    lying = [i["item"] for i in host.cmd({"cmd": "items_near"})["items"]]
    expect("cosmetic" not in lying, f"the host plays on without the broken item ({lying})")
