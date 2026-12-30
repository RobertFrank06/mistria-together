"""A farmhand's game comes back under a new number while its old connection is not known to
be dead: the old one is gone at once, or it gets a share of the shipping box and holds up
the night. Another game is not taken for it."""
from gametest import expect_equal, until
from gametest.scenarios._night import go_home

NAME = "same_game_new_number"
TAGS = ("night", "wallet")
PLAYERS = 2


def run(session):
    session.connect()
    host, guest = session.all
    go_home(session.all)
    guest.cmd({"cmd": "bed", "action": "sleep"})
    until(lambda: host.state()["night"]["ready"], "the farmhand to be ready", 15)
    got = host.cmd({"cmd": "same_game_again"})
    expect_equal(got["ids"], [77], "only the new number is left")
    expect_equal(got["ready"], [], "the old one is not waited for")
