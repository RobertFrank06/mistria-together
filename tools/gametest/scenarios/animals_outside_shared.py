"""Animals let out (the coop door, the Big Bell) stand on the farm; one left
outside at night loses hearts (Stable.gml, `left_outside_penalty`), decided by
the host's day end from where the animal is in the host's game. So where the
animals are must be the same for both players: the host lets them out, the
farmhand sees them out; the farmhand brings them in, the host has them in."""
import time

from gametest import expect_equal
from gametest.scenarios.animal_products import night

NAME = "animals_outside_shared"
TAGS = ("animals", "sync")
PLAYERS = 2
SETUP = "farm"


def outside(g, go=None):
    return g.cmd({"cmd": "animals_out", "go": go} if go else {"cmd": "animals_out"})["outside"]


def wait_outside(g, want, timeout=15):
    deadline = time.time() + timeout
    n = outside(g)
    while n != want and time.time() < deadline:
        time.sleep(0.5)
        n = outside(g)
    return n


def run(session):
    session.connect()
    host, guest = session.host, session.guests[0]
    host.cmd({"cmd": "animal_add"})
    night(session)
    expect_equal((outside(host), outside(guest)), (0, 0), "the chicken starts in the coop on both")
    expect_equal(outside(host, "out"), 1, "the host lets the chicken out")
    expect_equal(wait_outside(guest, 1), 1, "the farmhand sees it outside")
    expect_equal(outside(guest, "in"), 0, "the farmhand brings it in")
    expect_equal(wait_outside(host, 0), 0, "the host has it in, so its night does not punish it")
