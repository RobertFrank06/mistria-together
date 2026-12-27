"""One farm's wallet, ledger and switches never reach another farm played in
the same run of the game: a New Game after hosting starts with none of them."""
from gametest import expect_equal

NAME = "farm_state_stays_with_farm"
TAGS = ("wallet", "farmhand")
PLAYERS = 1


def settings(game):
    return game.cmd({"cmd": "farm_settings"})


def run(session):
    game = session.host
    game.cmd({"cmd": "session_host", "wallet": "shared", "mines": False})
    game.wait(lambda s: s.get("online"), "host online", 40)
    game.cmd({"cmd": "wallet", "mode": "separate"})   # asked for, for tomorrow
    before = settings(game)
    expect_equal((before["wallet"], before["pending"], before["mines"]), ("shared", "separate", False),
                 "the first farm has its own settings")
    game.cmd({"cmd": "session_off"})
    game.cmd({"cmd": "quit_to_title"})
    game.wait(lambda s: s.get("title"), "back at the title", 60)
    game.cmd({"cmd": "title_new"})
    game.wait(lambda s: s.get("in_world"), "in the new farm", 90)
    after = settings(game)
    expect_equal(after["wallet"], "separate", "a farm never hosted has no shared wallet yet")
    expect_equal(after["pending"], "", "with no wallet change queued")
    expect_equal(after["mines"], True, "and shared mines")
    expect_equal(after["farmhands"], 0, "and no farmhands in its ledger")
