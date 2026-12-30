"""Feed in a trough is the farm's: what a farmhand puts in reaches the host, whose night
feeds the animals from it, and both see the same. When both fill the last place at once,
the farmhand gets its feed back."""
import time

from gametest import expect, expect_equal, until
from gametest.scenarios.animal_products import night

NAME = "trough_shared"
TAGS = ("animals", "sync")
PLAYERS = 2
SETUP = "farm"
FEED = "grass_seed"


def run(session):
    session.connect()
    host, guest = session.all
    dyn = host.cmd({"cmd": "animal_add"})["dyn"]
    night(session)
    until(lambda: guest.cmd({"cmd": "animals"})["count"] == 1, "the farmhand to have the animal", 30)

    def trough(g, **kw):
        return g.cmd({"cmd": "trough", "dyn": dyn, **kw})["l"]

    def filled(g):
        return len([i for i in trough(g) if i])

    def same():
        return trough(host) == trough(guest)
    for g in session.all:
        trough(g, empty=True)
    time.sleep(1.5)
    size = len(trough(host))
    trough(guest, put=FEED)
    until(lambda: filled(host) == 1, "the farmhand's feed in the host's trough", 10)
    trough(host, put=FEED)
    until(lambda: filled(guest) == 2 and same(), "the host's feed in the farmhand's trough", 10)
    expect_equal((filled(host), filled(guest)), (2, 2), "two in both")

    while filled(host) < size - 1:
        trough(host, put=FEED)
    until(lambda: filled(guest) == size - 1, "one place left for the farmhand too", 10)
    had = guest.cmd({"cmd": "inv_count", "item": FEED})["count"]
    trough(host, put=FEED)
    trough(guest, put=FEED)
    until(lambda: guest.cmd({"cmd": "inv_count", "item": FEED})["count"] == had + 1, "the farmhand to get its feed back", 10)
    expect(filled(host) == size and same(), "a full trough in both games")
    night(session)
    time.sleep(2)
    expect_equal(filled(host), size - 1, "the night fed the animal from it")
    expect(same(), "and both have the same left")
    expect(not any(g.state()["tick_errors"] for g in session.all), "no errors")
