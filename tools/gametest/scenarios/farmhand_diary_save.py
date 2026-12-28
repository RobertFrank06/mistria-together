"""The bedside diary saves a farmhand too: the save is the one it joins with."""
from gametest import expect, expect_equal, join_farmhand, until

NAME = "farmhand_diary_save"
TAGS = ("farmhand",)
PLAYERS = 2
MODES = ["new", "title"]


def run(session):
    host, guest = session.host, session.guests[0]
    host.cmd({"cmd": "session_host"})
    host.wait(lambda s: s.get("online"), "host online", 40)
    join_farmhand(session, guest, "Mia")
    guest.cmd({"cmd": "save"})
    before = guest.save_files()
    guest.cmd({"cmd": "xp", "skill": "farming", "amount": 77})
    xp = guest.cmd({"cmd": "xp", "skill": "farming"})["xp"]
    guest.cmd({"cmd": "diary"})
    until(lambda: guest.cmd({"cmd": "night_state"})["eod_popup"], "the question", 10)
    guest.cmd({"cmd": "popup_close", "index": 1})
    until(lambda: guest.save_files() != before, "the save", 10)
    after = guest.save_files()
    expect_equal(sorted(after), sorted(before), "it is the farmhand's own save, no second file")
    guest.cmd({"cmd": "exit_unsaved"})
    guest.wait(lambda s: s.get("title"), "back at the title", 60)
    join_farmhand(session, guest, "")
    expect(xp >= 77 and guest.cmd({"cmd": "xp", "skill": "farming"})["xp"] == xp, "what was learned before the diary save is still there")
