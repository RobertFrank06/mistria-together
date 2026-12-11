"""A farmhand goes on a date (a scene with the partner, then hearts, a photo
and the date history, all personal). The host plays on meanwhile, and the
host's hearts and history do not change."""
import time

from gametest import expect

NAME = "date_farmhand"
TAGS = ("scene", "progress")
PLAYERS = 2
SETUP = "farm"
D = {"cmd": "date_info"}


def run(session):
    session.connect()
    host, guest = session.host, session.guests[0]
    h0, g0 = host.cmd(D), guest.cmd(D)
    guest.cmd({"cmd": "date_start"})
    time.sleep(0.5)
    host_t0 = host.state().get("time")
    deadline = time.time() + 150
    while time.time() < deadline:
        info = guest.cmd(D)
        if not info["scene"] and info["dates"] > g0["dates"]:
            break
        guest.cmd({"cmd": "textbox_next"})
        time.sleep(0.2)
    hs = host.state()
    g1, h1 = guest.cmd(D), host.cmd(D)
    print(f"    farmhand {g0} -> {g1}; host {h0} -> {h1}; host time {host_t0} -> {hs.get('time')}")
    expect(g1["dates"] == g0["dates"] + 1, "the date is in the farmhand's history")
    expect(g1["hearts"] > g0["hearts"], "the farmhand's hearts with Celine went up")
    expect(h1["dates"] == h0["dates"] and h1["hearts"] == h0["hearts"], "the host's hearts and history are unchanged")
    expect(hs.get("in_world") and not hs.get("paused"), "the host played on")
