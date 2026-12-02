"""H2 of the 1.2.2 review (git history of REVIEW.md): a new farmhand who joins a shared-wallet farm must have
their own gold put aside in the save tag on the very first save."""
import json
import time

from gametest import dismiss_customization, expect, join_farmhand

NAME = "wallet_first_day_tag"
TAGS = ("wallet",)
PLAYERS = 2
MODES = ["new", "title"]


def run(session):
    host, guest = session.host, session.guests[0]
    host.cmd({"cmd": "menu", "action": "host"})
    host.wait(lambda s: s.get("online"), "host online", 40)
    host.cmd({"cmd": "gold", "set": 1000})
    host.cmd({"cmd": "wallet", "mode": "shared", "now": True})
    join_farmhand(session, guest, "Mia")
    dismiss_customization(guest)
    time.sleep(3)
    ident = guest.cmd({"cmd": "save_info"})["ident"]
    guest.cmd({"cmd": "save"})
    time.sleep(2)
    tag = guest.data / "mod_data" / "mistria_together" / "saves" / f"{ident}.json"
    expect(tag.exists(), "the farmhand save has a tag")
    data = json.loads(tag.read_text())
    expect("personal" in data, f"the first save keeps the farmhand's own gold aside ({data})")
