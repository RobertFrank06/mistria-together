"""The farmhand leaves with the child on their back: it is in the host's house again, not
gone until they come back."""
from gametest import expect_equal, settle, until
from gametest.scenarios._couple import C

NAME = "child_parent_leaves"
TAGS = ("farmhand", "progress")
PLAYERS = 2
FPS = 60


def run(session):
    session.connect()
    host, guest = session.all
    host.cmd({**C, "married": True})
    couple = host.cmd(C)["list"][0]
    side = "b" if couple["a"] == "host" else "a"
    host.cmd({**C, "carry": side})
    until(lambda: len(guest.cmd(C)["kids"]) == 1, "the farmhand to carry the child", 15)
    expect_equal(host.cmd(C)["kids"], [], "the host does not")
    settle(guest)
    guest.cmd({"cmd": "quit_to_title"})
    guest.wait(lambda s: s.get("title"), "the farmhand left", 60)
    until(lambda: len(host.cmd(C)["kids"]) == 1, "the child to be with the host", 40)
    expect_equal(host.state()["tick_errors"], {}, "no errors")
