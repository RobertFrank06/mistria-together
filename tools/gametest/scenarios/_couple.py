"""Helpers for the scenarios about two players who are a couple."""
from gametest import settle, teleport, until
from gametest.scenarios._night import cal, go_home

C = {"cmd": "couple"}


def beside(host, guest):
    teleport([host], "farm", 1000, 700)
    teleport([guest], "farm", 1030, 700)
    for g in (host, guest):
        settle(g)
    until(lambda: host.cmd({"cmd": "lying"})["others"] and guest.cmd({"cmd": "lying"})["others"], "each to see the other", 15)


def answer(game, page, label):
    until(lambda: game.cmd({"cmd": "ui_page"}).get("id") == page, f"the question on {game.name}'s screen", 10)
    game.cmd({"cmd": "ui_tap", "label": label})


def sleep_all(session):
    go_home(session.all)
    c0 = cal(session.host)
    for g in session.all:
        g.cmd({"cmd": "bed", "action": "sleep"})
    return c0
