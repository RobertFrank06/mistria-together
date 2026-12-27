"""A farmhand who first joins on a Saturday finds the market the host has."""
from gametest import dismiss_customization, expect, expect_equal, join_farmhand, settle, until
from gametest.scenarios._night import cal, finish_night, go_home

NAME = "market_join_saturday"
TAGS = ("progress", "farmhand")
PLAYERS = 2


def run(session):
    host, guest = session.host, session.guests[0]
    host.cmd({"cmd": "session_host"})
    host.wait(lambda s: s.get("online"), "host online", 40)
    for scene in ("repair_the_bridge_pt_2", "unlocking_the_mines_pt_2"):
        host.cmd({"cmd": "scene_mark", "id": scene})
    host.cmd({"cmd": "calendar", "day": 4})     # Friday; the night brings Saturday
    go_home([host])
    c0 = cal(host)
    host.cmd({"cmd": "bed", "action": "sleep"})
    finish_night([host], c0)
    settle(host, 60)
    h = host.cmd({"cmd": "market"})
    expect(h["active"] and h["stalls"] > 0, f"the host has a market ({h['stalls']} stalls)")
    join_farmhand(session, guest, "Mia")
    dismiss_customization(guest)
    settle(guest, 60)
    expect_equal(cal(guest), cal(host), "the same day")
    until(lambda: guest.cmd({"cmd": "market"})["active"], "the farmhand to have the market", 20)
    g = guest.cmd({"cmd": "market"})
    expect_equal(g["stalls"], h["stalls"], "with the same stalls")
    expect_equal(g["inn"], h["inn"], "and the Inn serves the same")
