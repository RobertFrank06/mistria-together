"""Escape goes one page back everywhere in the Multiplayer screens, also out of
a text input, and closes the last one."""
import json

from gametest import expect, join_farmhand, settle, until
from gametest.scenarios._night import go_home

NAME = "menu_escape"
TAGS = ("menu",)
QUICK = True
PLAYERS = 2
MODES = ["new", "title"]


def page(g):
    return g.cmd({"cmd": "ui_page"})


def go(g, label, to):
    g.cmd({"cmd": "ui_tap", "label": label})
    until(lambda: page(g)["id"].startswith(to), f"{label} opens {to}", 10)


def escape(g, to):
    was = page(g)["id"]
    until(lambda: page(g)["open"], f"{was} has opened", 5)    # it takes no keys before
    g.cmd({"cmd": "ui_escape"})
    if to is None:
        until(lambda: not page(g)["popup"], f"Escape closes {was}", 5)
    else:
        until(lambda: page(g)["id"] == to and page(g)["popup"], f"Escape in {was} goes back to {to}", 5)


def run(session):
    host, guest = session.host, session.guests[0]
    until(lambda: guest.cmd({"cmd": "title_button"}).get("unlocked"), "the title's buttons", 40)
    guest.cmd({"cmd": "friend_add", "name": "Pal", "addr": "example.invalid"})
    guest.cmd({"cmd": "ui_open", "page": "join"})
    until(lambda: page(guest)["id"] == "mp_join", "the Join tab", 5)
    go(guest, "Pal", "friend")
    escape(guest, "mp_join")
    go(guest, "Add server", "input:")
    escape(guest, "mp_join")
    go(guest, "Add server", "input:")
    guest.cmd({"cmd": "ui_type", "text": "other.invalid"})
    until(lambda: page(guest)["id"] == "add_friend", "the address is taken", 5)
    go(guest, "Save", "input:")
    escape(guest, "mp_join")
    expect(sum(l == "Pal" for l in page(guest)["labels"]) == 1, "nothing was saved by leaving")
    go(guest, "Host", "mp_host")
    go(guest, "New", "new_farm")
    escape(guest, "mp_host")
    escape(guest, None)

    # In the world: from the journal, and back to it.
    host.cmd({"cmd": "ui_open", "page": "journal"})
    until(lambda: host.cmd({"cmd": "journal_button"})["there"], "the journal's Multiplayer button", 10)
    until(lambda: page(host)["id"] == "panel", "the panel", 10)
    go(host, "Host this farm", "host_settings")
    go(host, "Password", "input:")
    escape(host, "host_settings")
    escape(host, "panel")
    go(host, "Host this farm", "host_settings")
    host.cmd({"cmd": "ui_tap", "label": "Start hosting"})
    host.wait(lambda s: s.get("online"), "host online", 40)
    host.cmd({"cmd": "journal_button"})
    until(lambda: page(host)["id"] == "panel" and "Say something" in page(host)["labels"], "the panel while hosting", 10)
    go(host, "Say something", "input:")
    escape(host, "panel")
    go(host, "Settings", "farm_settings")
    go(host, "Money", "wallet_confirm")
    escape(host, "farm_settings")
    escape(host, "panel")
    go(host, "Stop hosting", "disconnect_confirm")
    escape(host, "panel")
    escape(host, None)
    expect(host.cmd({"cmd": "journal_button", "look": True})["there"], "the journal is still open")
    host.cmd({"cmd": "ui_escape"})
    until(lambda: not host.state().get("paused"), "Escape closes the journal too", 5)
    expect(host.state()["online"], "and nothing of it ended the session")

    # Out of the bed while waiting for the others.
    join_farmhand(session, guest, "Mia")
    go_home([guest])
    settle(guest)
    guest.cmd({"cmd": "bed", "action": "sleep"})
    until(lambda: page(guest)["popup"] and guest.cmd({"cmd": "lying"})["lying"], "the farmhand in bed", 10)
    guest.cmd({"cmd": "ui_escape"})
    until(lambda: not page(guest)["popup"] and not guest.cmd({"cmd": "lying"})["lying"], "Escape gets it up", 5)
