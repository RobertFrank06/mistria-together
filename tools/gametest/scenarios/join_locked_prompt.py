"""UI: joining a locked farm asks for the password; a wrong one is refused
with a popup before any world is entered, the right one reaches the farmhand
step."""
import os
import signal
import time

from gametest import expect, until

NAME = "join_locked_prompt"
TAGS = ("menu",)
PLAYERS = 2
MODES = ["new", "title"]


def page(g):
    return g.cmd({"cmd": "ui_page"})


def wait_page(g, pid, timeout=8):
    until(lambda: page(g)["id"] == pid, f"page {pid}", timeout)
    return page(g)


def choose_host(guest):
    guest.cmd({"cmd": "ui_open", "page": "join"})
    wait_page(guest, "mp_join")
    until(lambda: any("(locked)" in l for l in page(guest)["labels"]), "the locked host under Nearby", 8)
    guest.cmd({"cmd": "ui_tap", "label": next(l for l in page(guest)["labels"] if "(locked)" in l)})


def run(session):
    host, guest = session.host, session.guests[0]
    host.cmd({"cmd": "session_host", "password": "right"})
    host.wait(lambda s: s.get("online"), "host online", 40)
    choose_host(guest)
    until(lambda: page(guest)["id"].startswith("input:Password for"), "the password prompt", 8)
    guest.cmd({"cmd": "ui_type", "text": "wrong"})
    wait_page(guest, "wrong_password", 20)
    time.sleep(1)
    expect(not guest.state().get("in_world"), "a wrong password enters no world")
    guest.cmd({"cmd": "ui_tap", "label": "OK"})
    choose_host(guest)
    until(lambda: page(guest)["id"].startswith("input:Password for"), "asked again", 8)
    # A companion that is slow to take the new question still shows the old
    # answer ("wrong password"): the game must not take it for this one.
    os.killpg(guest.companion.pid, signal.SIGSTOP)
    try:
        guest.cmd({"cmd": "ui_type", "text": "right"})
        time.sleep(1.5)
        expect(page(guest)["id"] != "wrong_password", "the earlier answer is not taken for the new question")
    finally:
        os.killpg(guest.companion.pid, signal.SIGCONT)
    p = wait_page(guest, "farmhand_step", 20)
    expect("Create farmhand" in p["labels"], "the right password reaches the farmhand step")
    guest.cmd({"cmd": "ui_tap", "label": "Create farmhand"})
    wait_page(guest, "input:Name your farmhand")
    guest.cmd({"cmd": "ui_type", "text": "Mia"})
    guest.wait(lambda s: s.get("in_world") and s.get("online"), "joined the locked farm", 90)
