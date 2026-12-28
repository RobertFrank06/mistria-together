"""Every Multiplayer page, opened with a real mouse where its buttons are drawn:
nothing is off the screen, over another button or wider than its button.
`menus_by_mouse_720p` is the same on the smallest screen."""
import sys
import time
from pathlib import Path

sys.path.insert(0, str(Path(__file__).resolve().parents[2]))
import playtest  # noqa: E402

from gametest import RIG, expect, game_screenshot, until

NAME = "menus_by_mouse"
TAGS = ("menu",)
PLAYERS = 2
MODES = ["new", "title"]


class Hand:
    def __init__(self, g):
        self.g, self.x, self.wrong, self.n = g, playtest.XDisplay(g), [], 0

    def page(self):
        return self.g.cmd({"cmd": "ui_page", "boxes": True})

    def click(self, box, view):
        sx = (box[0] + box[2]) / 2 * self.x.w / view[0]
        sy = (box[1] + box[3]) / 2 * self.x.h / view[1]
        playtest._pointer(self.x, sx, sy)
        time.sleep(0.15)
        self.x.button(1, True)
        time.sleep(0.07)
        self.x.button(1, False)

    def check(self, name):
        """Measure and photograph the page that is open."""
        until(lambda: self.g.cmd({"cmd": "ui_page"})["open"], f"{name} has opened", 8)
        time.sleep(0.5)
        p = self.page()
        w, h = p["view"]
        self.n += 1
        game_screenshot(self.g, RIG / "screenshots" / "mouse" / f"{self.x.w}x{self.x.h}" / f"{self.g.name}_{self.n:02}_{name}.png")

        def bad(what):
            self.wrong.append(f"{name}: {what}")
            print(f"    WRONG {name}: {what}")

        for part in ("popup", "header"):
            b = p.get(part)
            if b and (b[0] < 0 or b[1] < 0 or b[2] > w or b[3] > h):
                bad(f"the {part} {b} is not all on the screen ({w}x{h})")
        listed = name in ("mp_join", "mp_host", "steam_invite")     # these scroll
        buttons = [i for i in p["items"] if not i["label"].startswith("text:")]
        for i in p["items"]:
            b = i["box"]
            if not listed and (b[0] < p["popup"][0] or b[2] > p["popup"][2] or b[1] < p["popup"][1] or b[3] > h):
                bad(f"{i['label']} {b} sticks out of {p['popup']}")
            if "text" in i and i["text"] > b[2] - b[0] - 4:
                bad(f"{i['label']}: text {i['text']} in a button of {b[2] - b[0]}")
        for n, a in enumerate(buttons):
            for c in buttons[n + 1:]:
                a_, c_ = a["box"], c["box"]
                if not listed and a_[0] < c_[2] and c_[0] < a_[2] and a_[1] < c_[3] and c_[1] < a_[3]:
                    bad(f"{a['label']} lies over {c['label']}")

    def go(self, label, to):
        until(lambda: self.g.cmd({"cmd": "ui_page"})["open"], f"the page with {label} has opened", 8)
        p = self.page()
        hit = next((i for i in p["items"] if i["label"] == label), None) or \
            next((i for i in p["items"] if i["label"].startswith(label)), None)
        expect(hit is not None, f"there is a button {label} on {p['id']}")
        self.click(hit["box"], p["view"])
        if to is None:
            until(lambda: not self.g.cmd({"cmd": "ui_page"})["popup"], f"clicking {label} closes the page", 6)
            return
        until(lambda: self.page()["id"].startswith(to), f"clicking {label} opens {to}", 6)
        self.check(to.rstrip(":"))


def friend(n, name, farm=None, **more):
    return {"addr": f"steam:{n}", "name": name, "farm": farm, "locked": False, "playing": farm is not None, **more}


def run(session):
    host, guest = session.host, session.guests[0]
    until(lambda: guest.cmd({"cmd": "title_button"}).get("unlocked"), "the title's buttons", 40)
    # Long names, and more rows than fit.
    steam = {"on": True, "join": "", "join_n": 0, "friends": [
        friend(1, "Maximiliane Wolkenstein", "Butterblume Valley", locked=True), friend(2, "Al", "Oak")]
        + [friend(n, f"WWWWWWWWWWWW{n}", online=n % 2 == 0) for n in range(3, 12)]}
    guest.cmd({"cmd": "fake_steam", "steam": steam})
    host.cmd({"cmd": "fake_steam", "steam": steam})
    guest.cmd({"cmd": "friend_add", "name": "Pal", "addr": "a-very-long-server-name.example.invalid:17777"})
    for g, name in ((guest, "title"), (host, "world")):
        game_screenshot(g, RIG / "screenshots" / "mouse" / f"{name}.png")

    m = Hand(guest)
    p = m.page()
    m.click(p["title"], p["view"])
    until(lambda: m.page()["id"] == "mp_join", "a click on Multiplayer opens the Join tab", 6)
    m.check("mp_join")
    m.go("Add server", "input:")
    m.go("Cancel", "mp_join")
    m.go("Host", "mp_host")
    m.go("New", "new_farm")
    m.go("Back", "mp_host")
    m.go("Join", "mp_join")
    m.go("Back", None)

    h = Hand(host)
    host.cmd({"cmd": "ui_open", "page": "journal"})
    until(lambda: "journal" in h.page(), "the journal's Multiplayer button", 10)
    time.sleep(1.0)
    game_screenshot(host, RIG / "screenshots" / "mouse" / f"{h.x.w}x{h.x.h}" / "journal.png")
    p = h.page()
    h.click(p["journal"], p["view"])
    until(lambda: h.page()["id"] == "panel", "a click on the journal's button opens the panel", 6)
    h.check("panel")
    h.go("Host this farm", "host_settings")
    h.go("Password", "input:")
    h.go("Cancel", "host_settings")
    h.go("Back", "panel")
    h.go("Host this farm", "host_settings")
    until(lambda: host.cmd({"cmd": "ui_page"})["open"], "the settings have opened", 8)
    p = h.page()
    h.click(next(i["box"] for i in p["items"] if i["label"] == "Start hosting"), p["view"])
    host.wait(lambda s: s.get("online"), "a click on Start hosting hosts", 40)
    time.sleep(1.5)
    if not host.cmd({"cmd": "ui_page"})["popup"]:
        p = h.page()
        h.click(p["journal"], p["view"])
    until(lambda: "Say something" in host.cmd({"cmd": "ui_page"})["labels"], "the panel while hosting", 10)
    h.check("panel")
    h.go("Invite friends", "steam_invite")
    h.go("Back", "panel")
    h.go("Say something", "input:")
    h.go("Cancel", "panel")
    h.go("Settings", "farm_settings")
    h.go("Money", "wallet_confirm")
    h.go("Cancel", "farm_settings")
    h.go("Back", "panel")
    h.go("Stop hosting", "disconnect_confirm")
    h.go("Cancel", "panel")
    h.go("Close", None)

    # A full farm, and a talkative one.
    host.cmd({"cmd": "fake_people", "names": ["Maximiliane Wolkenstein"] + [f"Player {n}" for n in range(2, 8)],
              "said": [["Maximiliane", "W" * 40], ["Al", "hi"], ["Al", "are you coming to the mines?"], ["Al", "x" * 80]]})
    time.sleep(0.5)
    p = h.page()
    h.click(p["journal"], p["view"])
    until(lambda: host.cmd({"cmd": "ui_page"})["popup"], "the panel of a full farm", 10)
    h.check("panel")
    h.go("Close", None)
    m.x.close()
    h.x.close()
    wrong = m.wrong + h.wrong
    expect(not wrong, f"every page fits and nothing overlaps: {wrong}")
