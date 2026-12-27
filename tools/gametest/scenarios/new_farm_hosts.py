"""A farm started with New in the Host tab is hosted by itself once the opening is
over, with no key or menu; one started with the game's own New Game is not."""
import time

from gametest import expect, until

NAME = "new_farm_hosts"
TAGS = ("menu",)
PLAYERS = 1
MODES = ["title"]
FRESH = True


def page(g):
    return g.cmd({"cmd": "ui_page"})


def run(session):
    g = session.host
    until(lambda: (g.cmd({"cmd": "title_button"}) or {}).get("exists"), "the title's buttons", 20)
    g.cmd({"cmd": "ui_open", "page": "host"})
    until(lambda: page(g)["id"] == "mp_host", "the Host tab", 8)
    g.cmd({"cmd": "ui_tap", "label": "New"})
    until(lambda: page(g)["id"] == "new_farm", "the question", 8)
    g.cmd({"cmd": "ui_tap", "label": "Start"})
    end = time.time() + 120
    looked = False
    while time.time() < end and not g.state().get("online"):
        now = g.cmd({"cmd": "opening_skip"})
        if now["creation"]:
            expect(not g.state().get("online"), "not hosted during the opening")
            g.cmd({"cmd": "opening_skip", "start": True})
            looked = True
        time.sleep(1)
    expect(looked, "the opening asked for the character")
    expect(g.state().get("online"), "the farm is hosted by itself")
    expect(g.cmd({"cmd": "opening_skip"})["location"] in ("farm", "player_home"), "on the farm")
    expect(g.state()["money"]["mode"] == "shared", "its money is shared")
    expect(g.state()["progress"]["mines"] is True, "its mines are shared")
