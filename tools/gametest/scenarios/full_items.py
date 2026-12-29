"""One player drops every item the game knows; the other must see the same (see _full.py)."""
from gametest import expect, until
from gametest.scenarios._full import TAGS, free  # noqa: F401

NAME = "full_items"
PLAYERS = 2
SETUP = "farm"


def run(session):
    session.connect()
    free(session.all)
    host = session.host
    names = host.cmd({"cmd": "names", "of": "item"})["names"]
    refused = []        # templates: a cosmetic or a scroll without saying which

    def lying(g):
        return sorted(i["item"] for i in g.cmd({"cmd": "items_near"})["items"])
    for i in range(0, len(names), 60):
        g, other = session.all[::1 if i // 60 % 2 else -1]
        no = g.cmd({"cmd": "drop_many", "list": names[i:i + 60]}, timeout=40)["refused"]
        refused += no
        until(lambda: lying(g) == lying(other) and len(lying(g)) >= min(60, len(names) - i) - len(no), f"items {i} to {i + 60} for both", 12)
        host.cmd({"cmd": "items_gone"})
        until(lambda: not lying(g) and not lying(other), "the ground to be clear", 12)
    print(f"    {len(names) - len(refused)} of {len(names)} items dropped; templates: {refused}")
    expect(len(refused) < 15, "only templates could not be dropped")
