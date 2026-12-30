"""Manual: a picture of every Multiplayer screen, for checking the look
(<rig>/screenshots/)."""
import time

from gametest import RIG, game_screenshot, until
from gametest.scenarios._menu import page

NAME = "ui_screenshots"
TAGS = ("menu",)
MANUAL = True
PLAYERS = 2
MODES = ["new", "title"]
OUT = RIG / "screenshots"


def shot(g, name):
    time.sleep(1)
    print(f"    shot {name}: {game_screenshot(g, OUT / f'{name}.png')}")


def tap(g, label, then):
    g.cmd({"cmd": "ui_tap", "label": label})
    until(lambda: page(g)["id"].startswith(then), then, 20)


FRIENDS = [{"addr": f"steam:{n}", "name": name, "farm": farm, "locked": locked, "playing": farm is not None, "online": online}
           for n, (name, farm, locked, online) in enumerate([
               ("Alex", "Hazel Farm", False, True), ("Sam", "Moonrise", True, True), ("Robin", None, False, True),
               ("Kim", None, False, True), ("Noa", None, False, False), ("Taylor", None, False, False),
               ("Jules", None, False, False), ("Remy", None, False, False)], 1)]
STEAM = {"on": True, "join": "", "join_n": 0, "friends": FRIENDS}


def run(session):
    host, guest = session.host, session.guests[0]
    host.cmd({"cmd": "session_host", "password": "pw"})
    host.wait(lambda s: s.get("online"), "host online", 40)
    until(lambda: guest.cmd({"cmd": "title_button"}).get("unlocked"), "the title's buttons", 40)
    shot(guest, "title_new")
    for g in session.all:
        g.cmd({"cmd": "fake_steam", "steam": STEAM})
    host.cmd({"cmd": "ui_open", "page": "journal"})
    shot(host, "journal")
    host.cmd({"cmd": "journal_button"})
    until(lambda: page(host)["id"] == "panel", "the panel", 10)
    shot(host, "panel_host")
    tap(host, "Invite friends", "steam_invite")
    host.cmd({"cmd": "ui_tap", "label": "Robin"})
    shot(host, "invite")
    tap(host, "Back", "panel")
    tap(host, "Settings", "farm_settings")
    shot(host, "farm_settings")
    tap(host, "Back", "panel")
    host.cmd({"cmd": "ui_tap", "label": "Close"})
    guest.cmd({"cmd": "friend_add", "name": "Mia's place", "addr": "10.0.0.5"})
    guest.cmd({"cmd": "ui_open", "page": "join"})
    until(lambda: any("(locked)" in l and " player" in l for l in page(guest)["labels"]), "host listed", 10)
    shot(guest, "join_tab")
    tap(guest, next(l for l in page(guest)["labels"] if " player" in l), "input:")
    shot(guest, "join_password")
    guest.cmd({"cmd": "ui_type", "text": "pw"})
    until(lambda: page(guest)["id"] == "farmhand_step", "farmhand step", 20)
    shot(guest, "farmhand_step")
    tap(guest, "Cancel", "mp_join")
    tap(guest, "Host", "mp_host")
    shot(guest, "host_tab_empty")
    # Host settings: from the host's own farm, at its title.
    host.cmd({"cmd": "session_off"})
    host.cmd({"cmd": "save"})
    host.cmd({"cmd": "quit_to_title"})
    host.wait(lambda s: s.get("title"), "host at the title", 60)
    until(lambda: host.cmd({"cmd": "title_button"}).get("unlocked"), "the title's buttons", 40)
    shot(host, "title_saves")
    host.cmd({"cmd": "ui_open", "page": "host"})
    until(lambda: page(host)["id"] == "mp_host", "host tab", 8)
    shot(host, "host_tab")
    tap(host, next(l for l in page(host)["labels"] if "Farm" in l), "host_settings")
    shot(host, "host_settings")
