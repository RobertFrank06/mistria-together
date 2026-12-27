"""A game that sits at the title screen stays known to the companion, which would
otherwise close Steam after 15 s: the friends list, "Join Game" and joining itself
are used right there."""
import time

from gametest import expect

NAME = "title_stays_known"
TAGS = ("menu", "smoke")
PLAYERS = 1
MODES = ["title"]


def run(session):
    host = session.host
    host.wait(lambda s: s.get("title"), "the title", 60)
    time.sleep(3)
    before = host.companion_out.read_text().count("game went away")
    beat = (host.ipc / "game.json").read_text()
    time.sleep(25)
    expect((host.ipc / "game.json").read_text() != beat, "the game gives signs of life at the title")
    expect(host.companion_out.read_text().count("game went away") == before, "the companion still knows it after 25 s")
