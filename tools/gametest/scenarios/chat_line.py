"""Text chat (decision 6): a line typed in the Multiplayer panel (F9) reaches
the other players, who see it as a toast and in the panel's last lines."""
from gametest import expect, until

NAME = "chat_line"
TAGS = ("sync", "menu")
PLAYERS = 2
SETUP = "farm"


def run(session):
    session.connect()
    host, guest = session.host, session.guests[0]
    host.cmd({"cmd": "ui_open", "page": "panel"})
    until(lambda: host.cmd({"cmd": "ui_page"})["id"] == "panel", "the panel opens", 10)
    labels = host.cmd({"cmd": "ui_page"})["labels"]
    expect("Say something" in labels, f"the panel has a chat button ({labels})")
    host.cmd({"cmd": "ui_tap", "label": "Say something"})
    host.cmd({"cmd": "ui_type", "text": "hello there"})
    until(lambda: any("hello there" in l for l in guest.cmd({"cmd": "chat_log"})["lines"]), "the farmhand to get the line", 15)
    lines = guest.cmd({"cmd": "chat_log"})["lines"]
    print(f"    the farmhand's chat: {lines}")
    expect(any("hello there" in l for l in host.cmd({"cmd": "chat_log"})["lines"]), "the host has its own line too")
    guest.cmd({"cmd": "ui_open", "page": "panel"})
    until(lambda: guest.cmd({"cmd": "ui_page"})["id"] == "panel", "the farmhand's panel opens", 10)
    texts = [l for l in guest.cmd({"cmd": "ui_page"})["labels"] if l.startswith("text:")]
    expect(any("hello there" in l for l in texts), f"the line is in the farmhand's panel ({texts})")
