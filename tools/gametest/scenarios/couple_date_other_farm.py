"""Two players' wedding day is not taken into the next farm played: an engagement to a
villager there keeps its own day."""
import time

from gametest import expect, settle
from gametest.scenarios._couple import beside

NAME = "couple_date_other_farm"
TAGS = ("farmhand",)
PLAYERS = 2
SETUP = "farm"


def run(session):
    host, guest = session.host, session.guests[0]
    # A farm played alone, with a wedding tomorrow.
    host.cmd({"cmd": "propose"})
    host.cmd({"cmd": "wedding_tomorrow"})
    alone = host.cmd({"cmd": "save"})["path"].split("/")[-1]
    host.cmd({"cmd": "quit_to_title"})
    host.wait(lambda s: s.get("title"), "the host at the title", 60)
    host.cmd({"cmd": "title_new"})
    host.wait(lambda s: s.get("in_world"), "another farm", 90)
    settle(host, 60)
    session.connect()
    beside(host, guest)
    host.cmd({"cmd": "couple", "engaged": True, "day": True})
    time.sleep(1.5)
    host.cmd({"cmd": "quit_to_title"})
    host.wait(lambda s: s.get("title"), "the host at the title", 60)
    host.cmd({"cmd": "title_load", "file": alone})
    host.wait(lambda s: s.get("in_world"), "the farm played alone", 90)
    settle(host, 60)
    time.sleep(1.5)
    w = host.cmd({"cmd": "wedding_info"})
    expect(w["engaged"] and w["date"] > w["now"], f"the wedding with the villager still has its day ({w})")
