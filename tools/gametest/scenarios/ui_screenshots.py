"""Manual: a picture of every Multiplayer screen, for checking the look
(<rig>/screenshots/). One game at a time is on screen, so each picture shows
the page named in its file name."""
import time

from gametest import RIG, screenshot, until

NAME = "ui_screenshots"
TAGS = ("menu",)
MANUAL = True
PLAYERS = 2
MODES = ["new", "title"]
OUT = RIG / "screenshots"


def shot(name):
    time.sleep(1.2)
    files = screenshot(None, OUT / f"{name}.png")
    print(f"    shot {name}: {[f.name for f in files]}")


def page(g):
    return g.cmd({"cmd": "ui_page"})


def run(session):
    host, guest = session.host, session.guests[0]
    host.cmd({"cmd": "session_host", "password": "pw"})
    host.wait(lambda s: s.get("online"), "host online", 40)
    time.sleep(3)   # the guest's title screen is up too
    host.cmd({"cmd": "ui_open", "page": "panel"})
    shot("panel_host")
    host.cmd({"cmd": "ui_tap", "label": "Farm settings"})
    shot("farm_settings")
    host.cmd({"cmd": "ui_tap", "label": "Back"})
    host.cmd({"cmd": "ui_tap", "label": "Close"})
    guest.cmd({"cmd": "friend_add", "name": "Mia's place", "addr": "10.0.0.5"})
    guest.cmd({"cmd": "ui_open", "page": "join"})
    until(lambda: any("(locked)" in l for l in page(guest)["labels"]), "host listed", 10)
    shot("join_tab")
    guest.cmd({"cmd": "ui_tap", "label": next(l for l in page(guest)["labels"] if "(locked)" in l)})
    until(lambda: page(guest)["id"].startswith("input:"), "password prompt", 8)
    shot("join_password")
    guest.cmd({"cmd": "ui_type", "text": "pw"})
    until(lambda: page(guest)["id"] == "farmhand_step", "farmhand step", 20)
    shot("farmhand_step")
    guest.cmd({"cmd": "ui_tap", "label": "Cancel"})
    time.sleep(0.5)
    guest.cmd({"cmd": "ui_open", "page": "join"})
    time.sleep(0.5)
    guest.cmd({"cmd": "ui_tap", "label": "Add server"})
    until(lambda: page(guest)["id"].startswith("input:"), "address prompt", 8)
    guest.cmd({"cmd": "ui_type", "text": "friend.example.net"})
    until(lambda: page(guest)["id"] == "add_friend", "add friend", 8)
    shot("add_friend")
    guest.cmd({"cmd": "ui_tap", "label": "Back"})
    time.sleep(0.5)
    guest.cmd({"cmd": "ui_tap", "label": "Back"})
    time.sleep(0.5)
    guest.cmd({"cmd": "ui_open", "page": "host"})
    shot("host_tab")
    guest.cmd({"cmd": "ui_tap", "label": "Back"})
    time.sleep(1)
    guest.cmd({"cmd": "ui_open", "page": "settings"})
    until(lambda: page(guest)["settings"], "settings", 10)
    time.sleep(1.5)
    guest.cmd({"cmd": "settings_category"})
    shot("settings_multiplayer")
    # Host settings: from the host's own farm, at its title.
    host.cmd({"cmd": "session_off"})
    host.cmd({"cmd": "save"})
    host.cmd({"cmd": "quit_to_title"})
    host.wait(lambda s: s.get("title"), "host at the title", 60)
    time.sleep(2)
    host.cmd({"cmd": "ui_open", "page": "host"})
    until(lambda: page(host)["id"] == "mp_host", "host tab", 8)
    host.cmd({"cmd": "ui_tap", "label": next(l for l in page(host)["labels"] if "Farm" in l)})
    until(lambda: page(host)["id"] == "host_settings", "host settings", 8)
    shot("host_settings")
