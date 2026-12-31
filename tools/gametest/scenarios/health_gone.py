"""Out of health: the scene at the clinic, then awake at home the same day with three
quarters of the health, and of the stamina that was left. With a protection scroll nothing
is lost. The others play on."""
from gametest import expect, expect_equal, until
from gametest.scenarios._night import cal

NAME = "health_gone"
TAGS = ("night", "scene")
PLAYERS = 2
SETUP = "farm"


def health(game):
    return game.cmd({"cmd": "health"})


def fall(session, game, scroll):
    game.cmd({"cmd": "health", "stamina": 40, "scroll": scroll})
    until(lambda: health(game)["stamina"] == 40, "the stamina is set", 5)
    day = cal(session.host)
    game.cmd({"cmd": "die"})
    until(lambda: health(game)["scene"] == "dying", "the scene at the clinic", 20)
    game.cmd({"cmd": "scene_skip"})
    until(lambda: health(game)["scene"] == "" and not health(game)["ending"] and game.state().get("in_world"), "awake again", 40)
    now = health(game)
    part = 1 if scroll else 0.75
    expect_equal(now["stamina"], round(40 * part), f"what is left of the stamina (scroll {scroll})")
    expect(abs(now["health"] - now["max"] * part) <= 1, f"and the health ({now})")
    expect_equal(now["scroll"], scroll, "the scroll is still there")
    until(lambda: "home" in health(game)["loc"], "at home", 20)
    expect_equal(cal(session.host), day, "the same day")
    for g in session.all:
        expect(not (g.state().get("night") or {}).get("held"), f"{g.name} does not wait for a night")


def run(session):
    session.connect()
    fall(session, session.guests[0], False)
    fall(session, session.host, False)
    fall(session, session.guests[0], True)
    for g in session.all:
        g.cmd({"cmd": "health", "scroll": False})
