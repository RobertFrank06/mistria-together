"""A farmhand names an animal anew and dresses it: the host has it too, so the next
morning keeps it. And the other way round."""
import time

from gametest import expect, expect_equal, until
from gametest.scenarios.animal_products import night

NAME = "animal_name_dress"
TAGS = ("animals", "sync")
PLAYERS = 2
SETUP = "farm"


def run(session):
    session.connect()
    host, guest = session.all
    host.cmd({"cmd": "animal_add"})
    night(session)
    until(lambda: guest.cmd({"cmd": "animals"})["count"] == 1, "the farmhand to have the animal", 30)
    time.sleep(2)
    idx = host.cmd({"cmd": "animal_list"})["list"][0]["idx"]

    def look(g, **kw):
        d = g.cmd({"cmd": "animal_dress", "idx": idx, **kw})
        return d["name"], d["wear"]
    can = host.cmd({"cmd": "animal_dress", "idx": idx})["can"]
    expect(len(can) > 1, f"it can wear something ({len(can)})")
    look(guest, name="Berta", wear=0)
    until(lambda: look(host) == look(guest), f"the host to know ({look(host)}, {look(guest)})", 10)
    expect_equal(look(host)[0], "Berta", "the new name")
    look(host, wear=1)
    until(lambda: look(guest) == look(host), "the farmhand to see what the host put on it", 10)
    night(session)
    time.sleep(2)
    expect_equal(look(guest), ("Berta", look(host)[1]), "kept in the morning")
