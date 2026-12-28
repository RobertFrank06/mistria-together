"""Every screen opens without an error and has the buttons the design names
(DESIGN.md section 10): the Join and Host tabs at the title, and the panel
while playing. A missing runtime function once made a menu throw and no scenario noticed."""
import json
import time

from gametest import expect, until

NAME = "menu_pages_open"
TAGS = ("menu",)
QUICK = True
PLAYERS = 2
MODES = ["new", "title"]


def page(g):
    return g.cmd({"cmd": "ui_page"})


def wait_page(g, pid, timeout=5):
    until(lambda: page(g)["id"] == pid, f"{g.name} shows page {pid}", timeout)
    return page(g)


def run(session):
    host, guest = session.host, session.guests[0]
    host.cmd({"cmd": "session_host"})
    host.wait(lambda s: s.get("online"), "host online", 40)

    # The panel while hosting.
    host.cmd({"cmd": "ui_open", "page": "panel"})
    p = wait_page(host, "panel")
    for label in ("Say something", "Pause game", "Settings", "Stop hosting", "Close"):
        expect(label in p["labels"], f"the panel has {label}")
    host.cmd({"cmd": "ui_tap", "label": "Settings"})
    p = wait_page(host, "farm_settings")
    expect("Money: shared" in p["labels"], "money is shared unless changed")
    expect(not any(l.startswith(("Town rank", "Shared mines")) for l in p["labels"]), "nothing older versions had")
    cfg = host.data / "mod_data" / "mistria_together" / "mistria_together.json"
    before = json.loads(cfg.read_text()).get("name_tags")
    host.cmd({"cmd": "ui_tap", "label": "Player names"})
    until(lambda: json.loads(cfg.read_text()).get("name_tags") == (not before), "the names setting changed", 5)
    wait_page(host, "farm_settings")
    host.cmd({"cmd": "ui_tap", "label": "Money: "})
    wait_page(host, "wallet_confirm")
    host.cmd({"cmd": "ui_tap", "label": "Cancel"})
    host.cmd({"cmd": "ui_open", "page": "panel"})
    wait_page(host, "panel")
    host.cmd({"cmd": "ui_tap", "label": "Stop hosting"})
    wait_page(host, "disconnect_confirm")
    host.cmd({"cmd": "ui_tap", "label": "Cancel"})
    time.sleep(0.5)
    expect(host.state().get("online"), "Cancel kept the session")

    # The Multiplayer screen at the title.
    guest.cmd({"cmd": "ui_open", "page": "join"})
    p = wait_page(guest, "mp_join")
    for label in ("[ Join ]", "Host", "Add server", "Back", "text:Friends", "text:Local"):
        expect(label in p["labels"], f"the Join tab has {label}")
    guest.cmd({"cmd": "ui_tap", "label": "Host"})
    p = wait_page(guest, "mp_host")
    expect("[ Host ]" in p["labels"], "the Host tab is shown")
    expect("text:No farms yet." in p["labels"], "a fresh player has no farms to host")
    guest.cmd({"cmd": "ui_tap", "label": "Join"})
    wait_page(guest, "mp_join")
    guest.cmd({"cmd": "ui_tap", "label": "Add server"})
    wait_page(guest, "input:Server address")
    guest.cmd({"cmd": "ui_type", "text": "example.invalid"})
    wait_page(guest, "add_friend")
    guest.cmd({"cmd": "ui_tap", "label": "Save"})
    wait_page(guest, "input:Server name")
    guest.cmd({"cmd": "ui_type", "text": "Pal"})
    p = wait_page(guest, "mp_join")
    expect("Pal" in p["labels"], "the saved server is listed")
    guest.cmd({"cmd": "ui_tap", "label": "Pal"})
    wait_page(guest, "friend")
    guest.cmd({"cmd": "ui_tap", "label": "Remove"})
    p = wait_page(guest, "mp_join")
    expect("Pal" not in p["labels"], "and removed again")
    guest.cmd({"cmd": "ui_tap", "label": "Back"})
