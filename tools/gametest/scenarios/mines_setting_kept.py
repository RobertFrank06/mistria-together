"""M19 of the 1.2.2 review (git history of REVIEW.md): the host's mines setting is kept in the host's save
tag. Mines are shared unless the farm has `mines_own` (no button sets it)."""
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
    expect(host.state()["progress"]["mines"] is True, "mines are shared without any setting")
    host.cmd({"cmd": "mines", "on": False})
    host.cmd({"cmd": "save"})
    time.sleep(2)
    tag = host.data / "mod_data" / "mistria_together" / "saves" / f"{ident}.json"
    expect(json.loads(tag.read_text()).get("mines_own") is True, "the host's save tag keeps mines of one's own")
    # The session ends and starts again: the switch must come back by itself.
    guest.cmd({"cmd": "session_off"})
    host.cmd({"cmd": "session_off"})
    host.wait(lambda s: not s.get("online"), "host offline", 20)
    host.cmd({"cmd": "session_host"})
    host.wait(lambda s: s.get("online"), "host online again", 40)
    guest.cmd({"cmd": "session_join", "addr": "127.0.0.1"})
    guest.wait(lambda s: s.get("online"), "guest back", 40)
    host.wait(lambda s: (s.get("progress") or {}).get("mines") is False, "the mines are each player's own again", 20)
    expect(True, "the mines switch survived the session")
