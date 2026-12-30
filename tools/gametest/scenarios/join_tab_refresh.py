"""The Join tab follows the nearby list without rebuilding itself when only a
player count changes (a rebuild loses the player's selection), and a join that
was cancelled leaves no second poll running for the next one."""
import time

from gametest import expect, expect_equal, until

NAME = "join_tab_refresh"
TAGS = ("menu",)
PLAYERS = 1
MODES = ["title"]


def farm(players, locked=False):
    return {"name": "Sam", "addr": "192.0.2.7", "players": players,
            "locked": locked, "farm_id": "1", "farm": "Fake"}


def run(session):
    game = session.host

    def page():
        return game.cmd({"cmd": "ui_page"})

    def row(text):
        return any(l.startswith("Fake") and text in l for l in page()["labels"])

    game.cmd({"cmd": "fake_lan", "games": [farm(1)]})
    game.cmd({"cmd": "ui_open", "page": "join"})
    until(lambda: row("1 player"), "the nearby farm is listed", 10)
    built = page()["seq"]
    game.cmd({"cmd": "fake_lan", "games": [farm(3)]})
    until(lambda: row("3 players"), "the player count follows", 10)
    expect_equal(page()["seq"], built, "without rebuilding the screen")
    game.cmd({"cmd": "fake_lan", "games": [farm(3, locked=True)]})
    until(lambda: row("(locked)"), "a farm that got locked is shown so", 10)
    expect(page()["seq"] != built, "by a rebuild: its button now asks for the password")
    game.cmd({"cmd": "fake_lan"})
    game.cmd({"cmd": "ui_tap", "label": "Back"})
    time.sleep(1)

    # Nobody answers at this address, so a join stays open for some seconds.
    def polls(again):
        game.cmd({"cmd": "join_probe", "again": again})
        time.sleep(3)
        return game.cmd({"cmd": "join_probe_end"})["polls"]

    once = polls(False)
    time.sleep(1)
    again = polls(True)
    expect(once > 0 and again < once * 1.5,
           f"after a cancel the next join is polled once ({again} polls, {once} without)")
