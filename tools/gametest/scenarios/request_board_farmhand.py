"""One request board for the farm, the host's (DESIGN section 3): a request the
farmhand takes is in both quest logs and off both boards."""
import time

from gametest import expect, expect_equal, until
from gametest.scenarios.animal_products import night

NAME = "request_board_farmhand"
TAGS = ("progress",)
PLAYERS = 2
SETUP = "farm"


def board(g, accept=False):
    return g.cmd({"cmd": "board", "accept": accept})


def run(session):
    session.connect()
    host, guest = session.host, session.guests[0]
    night(session)
    until(lambda: board(host)["board"] and board(host)["board"] == board(guest)["board"], "the same board after a night", 30)
    took = board(guest, True)["took"]
    expect(took != "", f"the farmhand took {took}")
    until(lambda: host.cmd({"cmd": "quest", "id": took})["active"], "the request to be in the host's quest log too", 15)
    until(lambda: took not in board(host)["board"], "and off the host's board", 15)
    expect_equal(board(guest)["board"], board(host)["board"], "one board")

    # The other player takes a request while this one looks at the board: it stays on the
    # board until the window is closed, or the button would take something that is not there.
    host.cmd({"cmd": "board_menu", "open": True})
    was = board(host)["board"]
    took = board(guest, True)["took"]
    expect(took != "", f"the farmhand took {took}")
    time.sleep(2)
    expect_equal(board(host)["board"], was, "the board stays as it is while the host reads it")
    host.cmd({"cmd": "board_menu", "open": False})
    until(lambda: took not in board(host)["board"] and host.cmd({"cmd": "quest", "id": took})["active"], "and changes after that", 10)
