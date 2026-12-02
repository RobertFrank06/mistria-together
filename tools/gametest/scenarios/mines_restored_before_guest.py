"""N4: shared mines switched on (here: restored from the host's save) while the
host is still alone must still give every player the same room list."""
import time

from gametest import expect, expect_same_world, join_farmhand, until

NAME = "mines_restored_before_guest"
TAGS = ("mines",)
PLAYERS = 2
MODES = ["new", "title"]


def run(session):
    host, guest = session.host, session.guests[0]
    host.cmd({"cmd": "menu", "action": "host"})
    host.wait(lambda s: s.get("online"), "host online", 40)
    host.cmd({"cmd": "mines", "on": True})
    host.cmd({"cmd": "menu", "action": "off"})
    host.wait(lambda s: not s.get("online"), "host offline", 20)
    # Hosting again, alone: the saved switch comes back before any guest exists.
    host.cmd({"cmd": "menu", "action": "host"})
    host.wait(lambda s: s.get("online"), "host online again", 40)
    until(lambda: host.cmd({"cmd": "mine_info"})["setting"], "the mines switch restored", 20)
    join_farmhand(session, guest, "Mia")
    guest.wait(lambda s: (s.get("progress") or {}).get("mines"), "the guest knows the mines are shared", 20)
    time.sleep(1)
    hi, gi = host.cmd({"cmd": "mine_info"}), guest.cmd({"cmd": "mine_info"})
    expect(hi["known"], "the host made the day's room list")
    expect(gi["known"], "the guest received it")
    expect(gi["rooms"] == hi["rooms"], f"same {len(hi['rooms'])} rooms on both games")
    for g in session.all:
        g.cmd({"cmd": "mine", "floor": 1})
    for g in session.all:
        g.wait(lambda s: s.get("loc") == "dng:1", f"{g.name} on floor 1", 90)
    time.sleep(3)
    expect_same_world(session.all, "grid", timeout=10)
