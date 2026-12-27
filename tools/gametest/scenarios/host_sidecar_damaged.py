"""A crash while saving damages the farm's own file (ledger, password, the farm's key).
Hosting from the title takes the copy of the save before, and does not write an empty
file over it."""
import json
import time

from gametest import expect_equal, until
from gametest.scenarios.host_from_title import wait_page

NAME = "host_sidecar_damaged"
TAGS = ("menu", "wallet")
PLAYERS = 2


def run(session):
    session.connect()
    host = session.host
    until(lambda: host.cmd({"cmd": "ledger"})["farmhands"], "the farmhand in the ledger", 20)
    ident = host.cmd({"cmd": "save_info"})["ident"]
    farm = host.cmd({"cmd": "save_info"})["name"] + " Farm"
    tag = host.data / "mod_data" / "mistria_together" / "saves" / f"{ident}.json"
    bak = tag.with_name(tag.name + ".bak")

    def full(path):
        try:
            return bool(json.loads(path.read_text()).get("farmhands"))
        except (OSError, ValueError):
            return False

    for path in (tag, bak):
        host.cmd({"cmd": "save"})
        until(lambda p=path: full(p), f"{path.name} to hold the ledger", 20)
    before = json.loads(bak.read_text())
    host.cmd({"cmd": "quit_to_title"})
    host.wait(lambda s: s.get("title"), "the host at the title", 60)
    whole = tag.read_text()
    tag.write_text(whole[: len(whole) // 2])
    time.sleep(2)
    host.cmd({"cmd": "ui_open", "page": "host"})
    wait_page(host, "mp_host")
    host.cmd({"cmd": "ui_tap", "label": farm})
    wait_page(host, "host_settings")
    host.cmd({"cmd": "ui_tap", "label": "Play"})
    host.wait(lambda s: s.get("in_world") and s.get("online"), "the host hosting again", 90)
    now = host.cmd({"cmd": "ledger"})["farmhands"]
    expect_equal(sorted(now), sorted(before["farmhands"]), "the farmhands are still in the ledger")
    host.cmd({"cmd": "save"})
    until(lambda: full(tag), "the file to be whole again", 20)
    expect_equal(json.loads(tag.read_text()).get("hk"), before.get("hk"), "and the farm keeps its key")
