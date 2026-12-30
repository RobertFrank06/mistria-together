"""The title screen has one button more than the game made room for: all of them
are on the screen, and Multiplayer flies in after New Game like the others."""
import time

from gametest import RIG, expect, game_screenshot, until

NAME = "title_buttons"
TAGS = ("menu",)
QUICK = True
PLAYERS = 1


def run(session):
    g = session.host
    g.cmd({"cmd": "save"})      # with a save there is Continue and Load too: seven
    g.cmd({"cmd": "quit_to_title"})
    g.wait(lambda s: s.get("title"), "back at the title", 60)
    seen = []
    until(lambda: (seen.append(g.cmd({"cmd": "title_button"})) or seen[-1].get("unlocked")) , "the Multiplayer button", 30, step=0.02)
    first = next(s for s in seen if s["exists"])
    expect(first["alpha"] == 0 and not first["unlocked"], "it is there, unseen, before it flies in")
    expect(all(s["rows"][1]["unlocked"] or not s["unlocked"] for s in seen if s["exists"]), "New Game comes first")
    time.sleep(3)
    end = g.cmd({"cmd": "title_button"})
    boxes = [r["bbox"] for r in end["rows"]]
    print(f"    screen {end['screen_h']}, buttons {boxes}")
    expect(len(boxes) == 7 and all(r["unlocked"] for r in end["rows"]), "seven buttons that can be pressed")
    expect(all(a[3] <= b[1] for a, b in zip(boxes, boxes[1:])), "one under the other")
    expect(boxes[-1][3] <= end["screen_h"], "and Exit is on the screen")
    g.cmd({"cmd": "title_button", "tap": True})
    until(lambda: g.cmd({"cmd": "ui_page"})["id"] == "mp_join", "the Multiplayer screen", 5)
    g.cmd({"cmd": "ui_escape"})
    until(lambda: not g.cmd({"cmd": "ui_page"})["popup"], "it is closed again", 5)

    # A newer version was downloaded: said once, at the title.
    g.cmd({"cmd": "fake_steam", "steam": {"on": False}, "update": "9.9.9"})
    until(lambda: g.cmd({"cmd": "ui_page"})["id"] == "update" and g.cmd({"cmd": "ui_page"})["open"], "the update is told", 10)
    expect("Close the game" in g.cmd({"cmd": "ui_page"})["labels"], "the game can be closed for it")
    shot = game_screenshot(g, RIG / "screenshots" / "update.png")
    print(f"    {shot}")
    g.cmd({"cmd": "ui_escape"})
    until(lambda: not g.cmd({"cmd": "ui_page"})["popup"], "or later", 5)
    time.sleep(2.5)
    expect(not g.cmd({"cmd": "ui_page"})["popup"], "and it is not told again")

    # One that cannot go in by itself.
    g.cmd({"cmd": "fake_steam", "steam": {"on": False}, "update": "", "update_by_hand": "9.9.10"})
    until(lambda: g.cmd({"cmd": "ui_page"})["id"] == "update_by_hand" and g.cmd({"cmd": "ui_page"})["open"], "that is told too", 10)
    print(f"    {game_screenshot(g, RIG / 'screenshots' / 'update_by_hand.png')}")
    g.cmd({"cmd": "ui_escape"})
    until(lambda: not g.cmd({"cmd": "ui_page"})["popup"], "and closed", 5)
