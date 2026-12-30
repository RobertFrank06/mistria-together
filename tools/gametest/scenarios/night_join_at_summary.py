"""L16 of the 1.2.2 review (git history of REVIEW.md): a player who joins while the host waits at the summary
gets the session clock (and it keeps running), not a frozen or missing one."""
import time

from gametest import dismiss_customization, expect, join_farmhand
from gametest.scenarios._clock import full
from gametest.scenarios._night import go_home

NAME = "night_join_at_summary"
TAGS = ("night",)
PLAYERS = 3


def run(session):
    host, p2, p3 = session.all
    host.cmd({"cmd": "session_host"})
    host.wait(lambda s: s.get("online"), "host online", 40)
    join_farmhand(session, p2, "Mia")
    dismiss_customization(p2)
    go_home([host, p2])
    host.cmd({"cmd": "faint"})
    host.wait(lambda s: (s.get("night") or {}).get("eod_button"), "host summary button", 60)
    # The host waits at its summary; a third player joins now.
    p3.cmd({"cmd": "title_join", "addr": "127.0.0.1", "name": "Late"})
    p3.wait(lambda s: s.get("online"), "p3 online while the host waits", 90)
    time.sleep(3)
    a = full(p3)["st"]
    time.sleep(4)
    b = full(p3)["st"]
    # Its farm comes at once too, not only when the host goes on.
    p3.wait(lambda s: (s.get("sync") or {}).get("adopted"), "the latecomer's farm while the host waits", 30)
    expect((host.cmd({"cmd": "night_state"}))["eod"], "the host is still at the summary")
    expect(b - a > 100, f"the latecomer's session clock runs ({a} -> {b})")
