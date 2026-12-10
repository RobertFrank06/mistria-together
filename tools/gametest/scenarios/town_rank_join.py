"""Whatever rank either player reached counts (DESIGN.md section 3): a
farmhand with a higher rank than the host joins, and the host is raised to
it."""
from gametest import expect, join_farmhand, until

NAME = "town_rank_join"
TAGS = ("progress", "farmhand")
PLAYERS = 2
MODES = ["new", "title"]
C = {"cmd": "renown"}


def run(session):
    host, guest = session.host, session.guests[0]
    host.cmd({"cmd": "session_host"})
    host.wait(lambda s: s.get("online"), "host online", 40)
    join_farmhand(session, guest, "Mia")
    # A rank of its own (as from separate-rank days), then a new session.
    guest.cmd({"cmd": "renown", "level": 20})
    guest.cmd({"cmd": "save"})
    guest.cmd({"cmd": "quit_to_title"})
    guest.wait(lambda s: s.get("title"), "back at the title", 60)
    join_farmhand(session, guest, "")
    until(lambda: host.cmd(C)["level"] >= 20, "the host is raised to the farmhand's rank", 20)
    h, f = host.cmd(C), guest.cmd(C)
    print(f"    host {h}, farmhand {f}")
    expect(h["effective"] == f["effective"], "both have the same rank")
