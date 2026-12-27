"""A farm hosted for the first time from inside a solo game keeps its host
record (wallet, password; shared mines are the default and need none) when hosting stops before the next save, and
hosting again offers the same password."""
import json

from gametest import expect, expect_equal, until

NAME = "host_first_time_kept"
TAGS = ("wallet", "menu")
PLAYERS = 1


def run(session):
    game = session.host
    game.cmd({"cmd": "quit_to_title"})
    game.wait(lambda s: s.get("title"), "back at the title", 60)
    game.cmd({"cmd": "title_new"})   # a farm that has no record yet
    game.wait(lambda s: s.get("in_world"), "in the new farm", 90)
    game.cmd({"cmd": "session_host", "password": "pw", "wallet": "shared", "mines": True})
    game.wait(lambda s: s.get("online"), "host online", 40)
    ident = game.cmd({"cmd": "save_info"})["ident"]
    game.cmd({"cmd": "session_off"})
    game.wait(lambda s: not s.get("online"), "offline again", 20)
    game.cmd({"cmd": "save"})
    path = game.data / "mod_data" / "mistria_together" / "saves" / f"{ident}.json"
    until(path.exists, "the farm's record beside the save", 10)
    tag = json.loads(path.read_text())
    expect_equal((tag.get("role"), tag.get("wallet"), tag.get("mines"), tag.get("password")),
                 ("host", "shared", None, "pw"), "the save made after stopping has the host record")

    game.cmd({"cmd": "ui_open", "page": "panel"})
    until(lambda: game.cmd({"cmd": "ui_page"}).get("id") == "panel", "the panel", 15)
    game.cmd({"cmd": "ui_tap", "label": "Host this farm"})
    until(lambda: game.cmd({"cmd": "ui_page"}).get("id") == "host_settings", "host settings", 15)
    buttons = json.dumps(game.cmd({"cmd": "ui_page"}))
    expect("Password: Set" in buttons, f"hosting again keeps the password ({buttons})")
