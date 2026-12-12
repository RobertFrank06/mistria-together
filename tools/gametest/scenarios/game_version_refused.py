"""Players on different game versions (decision 1, docs/MECHANICS.md,
"Different versions"): a farmhand whose game version differs from the host's
refuses the session and goes back to the title with a notice. The host's
`hi` carries its game version (`gv`); here the host claims another one. With
the same version, a different mod list only warns."""
import time

from gametest import dismiss_customization, expect, join_farmhand, settle, until

NAME = "game_version_refused"
TAGS = ("farmhand", "sync")
PLAYERS = 2


def run(session):
    host, guest = session.host, session.guests[0]
    host.cmd({"cmd": "session_host"})
    host.wait(lambda s: s.get("online"), "host online", 40)
    # A different mod list: warned about, still online.
    host.cmd({"cmd": "fake_versions", "mods": {"some_other_mod": "1.0.0"}})
    join_farmhand(session, guest, "Mia")
    dismiss_customization(guest)
    settle(guest, 30)
    time.sleep(3)
    expect(guest.state().get("online"), "a different mod list does not refuse the join")
    guest.cmd({"cmd": "save"})
    time.sleep(1)
    guest.cmd({"cmd": "quit_to_title"})
    guest.wait(lambda s: s.get("title"), "the farmhand left", 60)
    # Another game version: refused.
    host.cmd({"cmd": "fake_versions", "gv": "{\"fake\":true}"})
    guest.cmd({"cmd": "title_join", "addr": "127.0.0.1", "name": ""})
    until(lambda: guest.state().get("title") or not guest.state().get("online"), "the farmhand to refuse", 60)
    time.sleep(4)
    expect(guest.state().get("title"), "the farmhand is back at the title after joining a host on another game version")
