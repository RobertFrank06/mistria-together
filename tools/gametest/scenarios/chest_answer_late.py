"""S5: a chest permission that arrives after the player has left the room does
not open the chest from afar, and the chest stays free for the others."""
from gametest import expect, teleport, until

NAME = "chest_answer_late"
TAGS = ("items",)
PLAYERS = 2
SETUP = "farm"


def state(game):
    return game.cmd({"cmd": "chest_state"})


def run(session):
    session.connect()
    host, guest = session.host, session.guests[0]
    info = host.cmd({"cmd": "bin_info"})
    x, y = info["x"], info["y"]
    # The guest asks for the chest and is gone before the answer comes.
    guest.cmd({"cmd": "chest_ask", "x": x, "y": y})
    teleport([guest], "player_home", 100, 100)
    guest.cmd({"cmd": "chest_answer"})
    expect(not state(guest)["menu"], "the chest does not open in another room")
    expect(state(guest)["held"] == "", "and the guest does not keep it locked")
    until(lambda: not state(host)["locks"], "the host to hear that it is free", 10)
    host.cmd({"cmd": "chest_open", "x": x, "y": y})
    until(lambda: state(host)["menu"], "the host's chest menu to open", 10)
    expect(state(host)["menu"], "the host can open it")
