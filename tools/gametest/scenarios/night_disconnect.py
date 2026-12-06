"""A ready guest who disconnects no longer blocks the host."""
import time

from gametest import expect, until
from gametest.scenarios._night import cal, finish_night, go_home

NAME = "night_disconnect"
TAGS = ("night",)
PLAYERS = 2


def run(session):
    session.connect()
    host, guest = session.host, session.guests[0]
    go_home(session.all)
    c0 = cal(host)
    guest.cmd({"cmd": "bed", "action": "sleep"})
    time.sleep(2)
    guest.cmd({"cmd": "session_off"})
    host.wait(lambda s: len(s.get("peers", [])) == 0, "guest gone", 20)
    host.cmd({"cmd": "bed", "action": "sleep"})
    finish_night([host], c0)
    expect(cal(host) == c0 + 86400, "host advanced alone")

    # The other way round: the host waits in bed and the only guest leaves.
    guest.cmd({"cmd": "session_join", "addr": "127.0.0.1"})
    guest.wait(lambda s: (s.get("sync") or {}).get("adopted"), "back on the farm", 60)
    host.wait(lambda s: len(s.get("peers", [])) == 1, "the guest is back", 40)
    go_home([host])
    host.cmd({"cmd": "bed", "action": "sleep"})
    until(lambda: (host.state().get("night") or {}).get("bed"), "the host waits in bed", 20)
    guest.cmd({"cmd": "session_off"})
    until(lambda: "everyone else left while waiting in bed" in host.log(), "the host is told why", 20)
    # The state file is a snapshot taken every so often: wait for one after the reset.
    until(lambda: not (host.state().get("night") or {}).get("bed"), "and is no longer waiting", 10)
