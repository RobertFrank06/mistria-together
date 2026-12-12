"""A farmhand who joins with a higher rank does not raise the farm
(DESIGN.md section 3): the host's rank stays, the farmhand keeps its own.
A farmhand below the farm is still raised (`town_rank_shared`)."""
import time

from gametest import expect, join_farmhand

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
    before = host.cmd(C)
    # A rank of its own (as from separate-rank days), then a new session.
    guest.cmd({"cmd": "renown", "level": 20})
    guest.cmd({"cmd": "save"})
    guest.cmd({"cmd": "quit_to_title"})
    guest.wait(lambda s: s.get("title"), "back at the title", 60)
    join_farmhand(session, guest, "")
    time.sleep(8)
    h, f = host.cmd(C), guest.cmd(C)
    print(f"    host {before} -> {h}, farmhand {f}")
    expect(h["level"] == before["level"], "the host's rank stays")
    expect(f["level"] >= 20, "the farmhand keeps its own, higher rank")
