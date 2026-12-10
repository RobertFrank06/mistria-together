"""The request board is each player's own (DESIGN: quests are personal). After
a night the farmhand has a board of its own, built from its own quest log;
a request it takes is in its log, not the host's, and stays on the host's
board for the host to take."""
from gametest import expect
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
    h, g = board(host)["board"], board(guest)["board"]
    print(f"    boards after a night: host {h}, farmhand {g}")
    expect(len(g) > 0, "the farmhand has requests on its board")
    took = board(guest, True)["took"]
    expect(took != "", f"the farmhand took {took}")
    expect(guest.cmd({"cmd": "quest", "id": took})["active"], "the request is in the farmhand's quest log")
    expect(not host.cmd({"cmd": "quest", "id": took})["active"], "and not in the host's")
    if took in h:
        expect(took in board(host)["board"], "it is still on the host's board")
