"""The host removes a player in the Multiplayer panel: a kicked one can join again, a banned
one cannot, not even as a new farmhand, until the host lets them back in."""
from gametest import expect, join_farmhand, until

NAME = "player_kick_ban"
TAGS = ("farmhand", "menu")
PLAYERS = 2
SETUP = "farm"


def page(game, name):
    until(lambda: game.cmd({"cmd": "ui_page"})["id"] == name, f"the page {name}", 10)
    return game.cmd({"cmd": "ui_page"})["labels"]


def tap(game, label, then):
    game.cmd({"cmd": "ui_tap", "label": label})
    return page(game, then)


def players(host):
    host.cmd({"cmd": "ui_open", "page": "panel"})
    page(host, "panel")
    return tap(host, "Players", "people")


def remove(host, guest, how):
    name = [l for l in players(host) if not l.startswith(("text:", "banned:")) and l != "Back"][0]
    tap(host, name, "people_remove")
    host.cmd({"cmd": "ui_tap", "label": how})
    guest.wait(lambda s: s.get("title"), "the farmhand is back at the title", 60)
    host.wait(lambda s: not s.get("peers"), "the host is alone again", 30)
    return name


def run(session):
    session.connect()
    host, guest = session.host, session.guests[0]
    name = remove(host, guest, "Kick")
    until(lambda: "removed you" in guest.state().get("notice_last", ""), "the farmhand is told", 30)
    join_farmhand(session, guest, name)

    remove(host, guest, "Ban")
    until(lambda: "banned you" in guest.state().get("notice_last", ""), "the farmhand is told", 30)
    shown = guest.state()["notice_shown"]
    guest.cmd({"cmd": "title_join", "addr": "127.0.0.1", "name": name}, timeout=45)
    until(lambda: guest.state().get("title") and guest.state()["notice_shown"] > shown, "the banned farmhand is sent away", 90)
    expect("banned you" in guest.state()["notice_last"], "and told why")
    host.wait(lambda s: not s.get("peers"), "the host is alone again", 30)

    expect(f"banned:{name}" in players(host), "the host sees who is banned")
    host.cmd({"cmd": "ui_tap", "label": f"banned:{name}"})
    until(lambda: not any(l.startswith("banned:") for l in host.cmd({"cmd": "ui_page"})["labels"]), "the ban is gone", 10)
    host.cmd({"cmd": "ui_tap", "label": "Back"})
    join_farmhand(session, guest, name)
