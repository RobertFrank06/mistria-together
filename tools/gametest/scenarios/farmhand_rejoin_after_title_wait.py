"""A farmhand leaves to the title, stays there a while (long enough for the
companion to give up on the idle game) and joins again in the same game
session: both sides must agree on where the message numbering restarts."""
import time

from gametest import dismiss_customization, expect, join_farmhand, settle

NAME = "farmhand_rejoin_after_title_wait"
TAGS = ("farmhand",)
PLAYERS = 2
MODES = ["new", "title"]


def run(session):
    host, guest = session.host, session.guests[0]
    host.cmd({"cmd": "session_host"})
    host.wait(lambda s: s.get("online"), "host online", 40)
    join_farmhand(session, guest, "Mia")
    dismiss_customization(guest)
    settle(guest, 30)
    guest.cmd({"cmd": "save"})
    time.sleep(1)
    guest.cmd({"cmd": "quit_to_title"})
    guest.wait(lambda s: s.get("title"), "guest back at the title", 60)
    # The companion drops the idle game meanwhile (its read timeout): wait
    # until the host has lost it, then a little longer.
    host.wait(lambda s: len(s.get("peers", [])) == 0, "the host to drop the idle farmhand", 60)
    time.sleep(2)
    guest.cmd({"cmd": "title_join", "addr": "127.0.0.1", "name": "Mia"})
    guest.wait(lambda s: s.get("in_world"), "guest in the world", 90)
    guest.wait(lambda s: s.get("online") and (s.get("sync") or {}).get("adopted"),
               "guest online with the host's world after the wait", 90)
    expect(True, "the farmhand rejoined after a long stay at the title")
