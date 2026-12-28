"""The Multiplayer pages without a mouse, as with a controller: every button of every
page can be reached with the directions and pressed, also the way in from the journal."""
import time

from gametest import RIG, expect, game_screenshot, until
from gametest.scenarios.menus_by_mouse import friend

NAME = "menus_by_controller"
TAGS = ("menu",)
PLAYERS = 2
MODES = ["new", "title"]


def run(session):
    g = session.guests[0]     # at the title first, then the host in the world

    def page():
        return g.cmd({"cmd": "ui_page", "boxes": True})

    def focus():
        return page().get("focus")

    def press(key):
        g.cmd({"cmd": "key", "key": key, "frames": 2})
        time.sleep(0.12)
        return focus()

    def opened(to):
        until(lambda: page()["id"].startswith(to) and g.cmd({"cmd": "ui_page"})["open"], f"{to} is open", 8)
        time.sleep(0.4)

    def walk(want=None):
        """Go through the page; stop on the button `want` if it is given."""
        seen = [press("Up")]
        for _ in range(12):
            seen.append(press("Up"))
            if seen[-1] == seen[-2]:
                break
        for _ in range(16):
            row = seen[-1]
            for side in ("Left", "Right"):
                if want and (seen[-1] or "").startswith(want):
                    return True
                seen.append(press(side))
            if want and (seen[-1] or "").startswith(want):
                return True
            seen.append(press("Down"))
            if seen[-1] == seen[-2] == row:
                break
        return False if want else set(seen)

    wrong = []

    def check(name):
        buttons = {i["label"] for i in page()["items"] if not i["label"].startswith("text:")}
        missed = buttons - walk()
        print(f"    {name}: {len(buttons)} buttons, not reached: {sorted(missed)}")
        wrong.extend(f"{name}: {m}" for m in missed)

    def go(label, to):
        expect(walk(label), f"{label} can be chosen")
        g.cmd({"cmd": "key", "key": "Interact", "frames": 2})
        if to:
            opened(to)

    until(lambda: g.cmd({"cmd": "title_button"}).get("unlocked"), "the title's buttons", 40)
    g.cmd({"cmd": "fake_steam", "steam": {"on": True, "join": "", "join_n": 0, "friends": [
        friend(1, "Alex", "Hazel"), friend(2, "Sam", "Oak"), friend(3, "Zoe"), friend(4, "Kim")]}})
    g.cmd({"cmd": "friend_add", "name": "Pal", "addr": "example.invalid"})
    g.cmd({"cmd": "ui_open", "page": "join"})
    opened("mp_join")
    check("mp_join")
    go("Pal", "friend")
    check("friend")
    go("Back", "mp_join")
    go("Host", "mp_host")
    check("mp_host")
    go("New", "new_farm")
    check("new_farm")
    go("Back", "mp_host")

    g = session.host
    g.cmd({"cmd": "fake_steam", "steam": {"on": True, "join": "", "join_n": 0, "friends": [
        friend(1, "Alex", "Hazel"), friend(3, "Zoe")]}})
    g.cmd({"cmd": "ui_open", "page": "journal"})
    until(lambda: "journal" in page(), "the journal's Multiplayer button", 15)
    time.sleep(1)
    game_screenshot(g, RIG / "screenshots" / "journal_glyph.png")
    g.cmd({"cmd": "key", "key": "Ride", "frames": 2})
    opened("panel")
    check("panel")
    go("Host this farm", "host_settings")
    check("host_settings")
    go("Start hosting", None)
    g.wait(lambda s: s.get("online"), "hosting", 40)
    time.sleep(1.5)
    g.cmd({"cmd": "key", "key": "Ride", "frames": 2})
    opened("panel")
    check("panel while hosting")
    go("Invite friends", "steam_invite")
    check("steam_invite")
    go("Back", "panel")
    go("Settings", "farm_settings")
    check("farm_settings")
    go("Back", "panel")
    go("Stop hosting", "disconnect_confirm")
    check("disconnect_confirm")
    expect(not wrong, f"every button can be reached: {wrong}")
