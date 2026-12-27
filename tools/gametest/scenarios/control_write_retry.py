"""A choice in the menu reaches the companion although its file cannot be written
at first, as when a virus scanner holds it (bridge review 6)."""
import json
import time

from gametest import expect, until

NAME = "control_write_retry"
TAGS = ("menu",)
PLAYERS = 1


def run(session):
    g = session.host

    def mode():
        try:
            return json.loads((g.ipc / "link.json").read_text()).get("mode")
        except (OSError, ValueError):
            return None

    g.cmd({"cmd": "session_host"})
    until(lambda: mode() == "host", "the companion hosts", 30)
    g.cmd({"cmd": "ipc_fail", "count": 3, "control": True})
    g.cmd({"cmd": "session_off"})
    time.sleep(0.2)
    expect(mode() == "host", "the first write did not arrive")
    until(lambda: mode() == "off", "the companion stops hosting", 10)
