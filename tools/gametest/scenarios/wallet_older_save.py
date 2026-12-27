"""Each save file of a farm keeps its own wallet and farmhand gold. Loading an
older one after a switch to the shared wallet brings back that day's gold, and
nothing is lost or made (saves review S4)."""
import time

from gametest import expect_equal, until
from gametest.scenarios._wallet import gold, setup_golds

NAME = "wallet_older_save"
TAGS = ("wallet",)
PLAYERS = 2
HOSTING = {"wallet": "separate"}
SETUP = "farm"


def run(session):
    session.connect()
    host = session.host
    setup_golds(session, 1000, 500)
    host.cmd({"cmd": "save", "manual": "12345"})
    host.cmd({"cmd": "wallet", "mode": "shared", "now": True})
    until(lambda: host.cmd({"cmd": "ledger"})["mode"] == "shared", "the shared wallet", 10)
    until(lambda: gold(host) == 1500, "the pool of both", 10)
    host.cmd({"cmd": "save"})
    time.sleep(1)

    def load(name):
        host.cmd({"cmd": "quit_to_title"})
        host.wait(lambda s: s.get("title"), "the title", 60)
        time.sleep(1)
        host.cmd({"cmd": "title_load", "file": name})
        host.wait(lambda s: s.get("in_world"), f"{name} loaded", 90)
        led = host.cmd({"cmd": "farm_settings"})
        return led["wallet"], gold(host), sum(f.get("gold", 0) for f in led["ledger"].values())

    expect_equal(load("-12345.sav"), ("separate", 1000, 500), "the older save has its own wallet and gold")
    expect_equal(load("autosave"), ("shared", 1500, 0), "and the newest save still has the shared one")
