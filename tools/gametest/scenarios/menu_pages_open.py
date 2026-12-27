"""Every screen opens without an error and has the buttons the design names
(DESIGN.md section 10): the Join and Host tabs at the title, the panel while
playing, and the Multiplayer section of the game's Settings. A missing runtime
function once made a menu throw and no scenario noticed."""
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
    for label in ("Say something", "Pause game", "Farm settings", "Stop hosting", "Close"):
        expect(label in p["labels"], f"the panel has {label}")
    host.cmd({"cmd": "ui_tap", "label": "Farm settings"})
    p = wait_page(host, "farm_settings")
    for label in ("Wallet: ", "Shared mines: ", "Town rank: "):
        expect(any(l.startswith(label) for l in p["labels"]), f"Farm settings has {label}")
    host.cmd({"cmd": "ui_tap", "label": "Shared mines: Off"})
    until(lambda: "Shared mines: On" in page(host)["labels"], "the mines switch in place", 5)
    host.cmd({"cmd": "ui_tap", "label": "Shared mines: On"})
    until(lambda: "Shared mines: Off" in page(host)["labels"], "and back", 5)
    host.cmd({"cmd": "ui_tap", "label": "Wallet: "})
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

    # The game's Settings screen has a Multiplayer section.
    time.sleep(1)
    guest.cmd({"cmd": "ui_open", "page": "settings"})
    until(lambda: page(guest)["settings"], "the game's Settings opened", 10)
    time.sleep(1.5)
    guest.cmd({"cmd": "settings_category"})
    p = wait_page(guest, "settings_multiplayer")
    expect("Show player names" in p["labels"] and "Multiplayer key" in p["labels"], f"the Multiplayer section ({p['labels']})")
    cfg = guest.data / "mod_data" / "mistria_together" / "mistria_together.json"
    import json
    before = json.loads(cfg.read_text()).get("name_tags")
    guest.cmd({"cmd": "ui_tap", "label": "Show player names"})
    until(lambda: json.loads(cfg.read_text()).get("name_tags") == (not before), "the names setting changed", 5)
    expect(True, "Show player names switches the setting")

    # The multiplayer key is changed there too, and the new key is bound.
    expect(json.loads(cfg.read_text()).get("menu_key") == "F9", "F9 is the default key")
    guest.cmd({"cmd": "ui_tap", "label": "Multiplayer key"})
    until(lambda: json.loads(cfg.read_text()).get("menu_key") == "F10", "the key setting changed", 5)
    until(lambda: "F10" in guest.state().get("menu_keys", []), "the new key is bound", 5)
    expect(True, "Multiplayer key moves from F9 to F10")
