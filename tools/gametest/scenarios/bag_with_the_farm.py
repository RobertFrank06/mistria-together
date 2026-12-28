"""What a farmhand carries always belongs to the same day as the farm, so nothing
is lost or doubled (saves review S1): after a crash of its own game it has what it
had, and after the host went back to its morning it has what it had then."""
import time

from gametest import expect_equal, join_farmhand, until

NAME = "bag_with_the_farm"
TAGS = ("farmhand", "items")
PLAYERS = 2
MODES = ["new", "title"]
HOSTING = {"wallet": "separate"}
ITEM = "turnip"


def count(g):
    return g.cmd({"cmd": "bag_count", "item": ITEM})["n"]


def known(host, n):
    """The host knows the farmhand carries n turnips."""
    until(lambda: host.cmd({"cmd": "bag_known", "item": ITEM})["n"] == n, f"the host to know of {n}", 10)


def host_back_to_its_save(host):
    host.cmd({"cmd": "exit_unsaved"})
    host.wait(lambda s: s.get("title"), "the host at the title", 60)
    time.sleep(1)
    host.cmd({"cmd": "title_load", "file": "autosave"})
    host.wait(lambda s: s.get("in_world"), "the host's save loaded", 90)
    host.cmd({"cmd": "session_host", **HOSTING})
    host.wait(lambda s: s.get("online"), "host online", 40)


def run(session):
    host, guest = session.host, session.guests[0]
    host.cmd({"cmd": "session_host", **HOSTING})
    host.wait(lambda s: s.get("online"), "host online", 40)
    join_farmhand(session, guest, "Mia")
    guest.cmd({"cmd": "give", "item": ITEM, "count": 2})
    known(host, 2)
    guest.cmd({"cmd": "save"})
    host.cmd({"cmd": "save"})           # both are at "their morning" with 2 turnips
    time.sleep(1)

    # The farmhand's game crashes: its save is the morning's, the farm goes on.
    guest.cmd({"cmd": "give", "item": ITEM, "count": 3})
    known(host, 5)
    guest.cmd({"cmd": "exit_unsaved"})
    guest.wait(lambda s: s.get("title"), "the farmhand at the title", 60)
    join_farmhand(session, guest, "")
    until(lambda: count(guest) == 5, "the farmhand to carry after the crash what it carried before", 10)

    # The farmhand leaves properly, then the host quits without sleeping.
    guest.cmd({"cmd": "quit_to_title"})
    guest.wait(lambda s: s.get("title"), "the farmhand at the title", 60)
    host_back_to_its_save(host)
    join_farmhand(session, guest, "")
    until(lambda: count(guest) == 2, "the farmhand to be back at the morning with the farm", 10)

    # The host quits without sleeping while the farmhand waits in its game.
    guest.cmd({"cmd": "give", "item": ITEM, "count": 4})
    gold = guest.cmd({"cmd": "save_info"})["gold"]
    guest.cmd({"cmd": "gold", "add": 70})
    known(host, 6)
    time.sleep(1.5)
    host_back_to_its_save(host)
    guest.wait(lambda s: s.get("online") and (s.get("sync") or {}).get("adopted"), "the waiting farmhand back", 90)
    until(lambda: count(guest) == 2, "the waiting farmhand to be back at the morning with the farm", 10)
    until(lambda: guest.cmd({"cmd": "save_info"})["gold"] == gold, "its gold too", 10)

    # Only the connection drops: what the farmhand has stays.
    guest.cmd({"cmd": "give", "item": ITEM, "count": 1})
    guest.restart_companion()
    guest.wait(lambda s: not s.get("online"), "the drop", 30)
    guest.wait(lambda s: s.get("online") and (s.get("sync") or {}).get("adopted"), "the farmhand back", 90)
    time.sleep(1)
    expect_equal(count(guest), 3, "a dropped connection changes nothing")
    known(host, 3)
    for g in session.all:
        expect_equal(g.state()["tick_errors"], {}, f"no errors on {g.name}")
