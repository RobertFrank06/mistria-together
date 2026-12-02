"""C1 of the 1.2.2 review (git history of REVIEW.md): going back to the title must switch the companion off, so
a later load of a solo save cannot join by itself."""
import json
import time

from gametest import dismiss_customization, expect, join_farmhand

NAME = "farmhand_title_resets_join"
TAGS = ("farmhand",)
PLAYERS = 2
MODES = ["new", "title"]


def control_mode(guest):
    try:
        return json.loads((guest.ipc / "control.json").read_text()).get("mode")
    except (OSError, ValueError):
        return None


def run(session):
    host, guest = session.host, session.guests[0]
    host.cmd({"cmd": "menu", "action": "host"})
    host.wait(lambda s: s.get("online"), "host online", 40)
    join_farmhand(session, guest, "Mia")
    dismiss_customization(guest)
    expect(control_mode(guest) == "join", f"the farmhand's control file says join ({control_mode(guest)})")
    guest.cmd({"cmd": "quit_to_title"})
    guest.wait(lambda s: s.get("title"), "guest back at the title", 60)
    deadline = time.time() + 15
    while time.time() < deadline and control_mode(guest) != "off":
        time.sleep(0.5)
    expect(control_mode(guest) == "off", f"back at the title the control file says off ({control_mode(guest)})")
    expect(not guest.state().get("online"), "and the guest is no longer online")
