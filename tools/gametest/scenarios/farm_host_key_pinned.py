"""X44: a farmhand pins the host's key at the first join and leaves a host
that shows another one (a stranger hosting the farm's id on a relay)."""
import time

from gametest import expect

NAME = "farm_host_key_pinned"
TAGS = ("farmhand",)
PLAYERS = 2
SETUP = "farm"


def run(session):
    session.connect()
    host, guest = session.host, session.guests[0]
    time.sleep(3)
    key = host.cmd({"cmd": "host_key"})["key"]
    expect(key != "", f"the host has a key ({key})")
    expect(guest.cmd({"cmd": "host_key"})["key"] == key, "the guest pinned it")
    # Control: the same host again is accepted and the guest stays.
    guest.cmd({"cmd": "session_off"})
    host.wait(lambda s: len(s.get("peers", [])) == 0, "guest gone", 20)
    guest.cmd({"cmd": "session_join", "addr": "127.0.0.1"})
    host.wait(lambda s: len(s.get("peers", [])) == 1, "guest back", 30)
    time.sleep(6)
    expect(guest.state().get("in_world") and not guest.state().get("title"), "the guest stays with the right key")
    guest.cmd({"cmd": "session_off"})
    host.wait(lambda s: len(s.get("peers", [])) == 0, "guest gone again", 20)
    host.cmd({"cmd": "host_key", "set": "forged-key"})
    guest.cmd({"cmd": "session_join", "addr": "127.0.0.1"})
    guest.wait(lambda s: s.get("title") or not s.get("in_world"), "the guest to leave the impostor", 60)
