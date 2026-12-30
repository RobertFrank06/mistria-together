"""One player asks two others, and both say yes: the second one is told that it is too late."""
from gametest import expect, expect_equal, settle, until
from gametest.scenarios._couple import C, answer

NAME = "proposal_too_late"
TAGS = ("progress",)
PLAYERS = 3
SETUP = "farm"


def run(session):
    session.connect()
    host, asker, other = session.all
    for g in session.all:
        settle(g)
    asker.cmd({"cmd": "give", "item": "tulip", "count": 2, "hold": True})
    asker.cmd({**C, "ask": other.state()["self_id"]})
    asker.cmd({**C, "ask": host.state()["self_id"]})
    answer(host, "proposal", "Yes!")
    until(lambda: len(other.cmd(C)["list"]) == 1, "the engagement to be known", 10)
    answer(other, "proposal", "Yes!")
    until(lambda: "toast: Too late" in other.log(), "the second one to be told", 8)
    expect_equal(len(host.cmd(C)["list"]), 1, "one couple")
    expect(all(not g.state()["tick_errors"] for g in session.all), "no errors")
