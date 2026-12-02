"""M19 of the 1.2.2 review (git history of REVIEW.md): the host's shared-mines switch is kept in the host's save
tag and comes back when the host hosts again."""
import json
import time

from gametest import expect

NAME = "mines_setting_kept"
TAGS = ("mines",)
PLAYERS = 2
SETUP = "farm"


def run(session):
    session.connect()
    host, guest = session.host, session.guests[0]
    ident = host.cmd({"cmd": "save_info"})["ident"]
    host.cmd({"cmd": "mines", "on": True})
    host.cmd({"cmd": "save"})
    time.sleep(2)
    tag = host.data / "mod_data" / "mistria_together" / "saves" / f"{ident}.json"
    expect(json.loads(tag.read_text()).get("mines") is True, "the host's save tag keeps the mines switch")
    # The session ends and starts again: the switch must come back by itself.
    guest.cmd({"cmd": "menu", "action": "off"})
    host.cmd({"cmd": "menu", "action": "off"})
    host.wait(lambda s: not s.get("online"), "host offline", 20)
    host.cmd({"cmd": "menu", "action": "host"})
    host.wait(lambda s: s.get("online"), "host online again", 40)
    guest.cmd({"cmd": "menu", "action": "join", "addr": "127.0.0.1"})
    guest.wait(lambda s: s.get("online"), "guest back", 40)
    host.wait(lambda s: (s.get("progress") or {}).get("mines") is True, "shared mines are on again", 20)
    expect(True, "the mines switch survived the session")
