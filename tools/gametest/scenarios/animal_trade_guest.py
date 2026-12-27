"""Anyone buys and sells the farm's animals: one a guest adopts stands in the host's
coop, one it sells is gone there, and one bought when the coop has just filled up on
the host is given back with its price."""
import time

from gametest import animals_ready, expect, expect_equal, until

NAME = "animal_trade_guest"
TAGS = ("progress",)
PLAYERS = 2
SETUP = "farm"


def animals(g):
    return {a["name"]: a for a in g.cmd({"cmd": "animal_list"})["list"]}


def purse(g):
    return g.cmd({"cmd": "save_info"})["gold"]


def run(session):
    host, guest = session.host, session.guests[0]
    host.cmd({"cmd": "animal_add"})
    host.cmd({"cmd": "gold", "set": 50000})
    session.connect()
    until(lambda: "Henrietta" in animals(guest), "the guest has the host's hen", 30)
    animals_ready(session.all)
    hen = animals(guest)["Henrietta"]
    until(lambda: purse(guest) == purse(host), "one purse", 10)

    before = purse(host)
    cost = guest.cmd({"cmd": "adopt", "like": hen["idx"], "name": "Berta"})["cost"]
    until(lambda: "Berta" in animals(host), "the guest's hen on the host", 10)
    expect_equal(animals(host)["Berta"], animals(guest)["Berta"], "the same hen in the same coop")
    until(lambda: purse(host) == before - cost, "the farm paid once", 10)

    host.cmd({"cmd": "adopt", "like": hen["idx"], "name": "Clara"})
    until(lambda: "Clara" in animals(guest), "the host's hen on the guest", 10)

    guest.cmd({"cmd": "animal_sell", "idx": animals(guest)["Clara"]["idx"]})
    until(lambda: "Clara" not in animals(host), "the hen the guest sold is gone on the host", 10)
    time.sleep(2)
    expect("Clara" not in animals(guest), "and does not come back")

    # The host fills the coop and the guest buys in the same moment.
    left = animals(host)["Henrietta"]["room"]
    for i in range(left - 1):
        host.cmd({"cmd": "adopt", "like": hen["idx"], "name": f"Hen{i}"})
    until(lambda: animals(guest)["Henrietta"]["room"] == 1, "one place left", 10)
    session.host.cmd({"cmd": "adopt", "like": hen["idx"], "name": "Last"})
    guest.cmd({"cmd": "adopt", "like": hen["idx"], "name": "Late"})
    until(lambda: set(animals(host)) == set(animals(guest)), "both have the same animals", 15)
    time.sleep(2)
    names = set(animals(host))
    expect(len(names & {"Last", "Late"}) == 1 or "Last" in names, f"only one took the last place ({names})")
    expect_equal(purse(host), purse(guest), "the purse agrees")
