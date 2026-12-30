"""The farm's password typed with a real keyboard and confirmed with the mouse or Enter,
changed and removed, on the title and inside a farm. On the title the hidden Continue
button took the clicks on Password and on the middle of a farm (2026-12-30)."""
import time

from gametest import RIG, expect_equal, game_screenshot, until
from gametest.scenarios.menus_by_mouse import Hand

NAME = "password_by_keyboard"
TAGS = ("menu",)
PLAYERS = 1
SETUP = "farm"
FRESH = True


def run(session):
    host = session.host
    h = Hand(host)

    def click(label, to):
        until(lambda: host.cmd({"cmd": "ui_page"})["open"], f"the page with {label}", 8)
        time.sleep(0.3)
        p = h.page()
        h.click(next(i["box"] for i in p["items"] if i["label"].startswith(label)), p["view"])
        until(lambda: h.page()["id"].startswith(to), f"{label} opens {to}", 6)
        time.sleep(0.5)

    def shot(n):
        game_screenshot(host, RIG / "screenshots" / "mouse" / f"password_{n}.png")

    def typed(text):
        for c in text:
            h.x.key(c)
            time.sleep(0.05)
        time.sleep(0.3)

    def stored():
        return host.cmd({"cmd": "host_setup"})["password"]

    def whole(where):
        click("Password: None", "input:")
        typed("abc")
        shot(where + "_typed")
        click("Confirm", "host_settings")
        shot(where + "_set")
        expect_equal(stored(), "abc", "the typed password is taken")
        click("Password: Set", "host_password")
        shot(where + "_popup")
        click("Change", "input:")
        typed("xy")
        h.x.key("Return")
        until(lambda: h.page()["id"] == "host_settings", "Enter confirms", 6)
        expect_equal(stored(), "xy", "the changed password is taken")
        click("Password: Set", "host_password")
        click("Remove", "host_settings")
        expect_equal(stored(), "", "the password is removed")

    host.cmd({"cmd": "ui_open", "page": "panel"})
    click("Host this farm", "host_settings")
    whole("farm")
    farm = host.cmd({"cmd": "save_info"})["name"] + " Farm"
    host.cmd({"cmd": "save"})
    host.cmd({"cmd": "quit_to_title"})
    until(lambda: host.cmd({"cmd": "title_button"}).get("unlocked"), "the title's buttons", 60)
    time.sleep(1)
    p = h.page()
    h.click(p["title"], p["view"])
    until(lambda: h.page()["id"] == "mp_join", "the Join tab", 6)
    click("Host", "mp_host")
    click(farm, "host_settings")
    whole("title")
    h.x.close()
