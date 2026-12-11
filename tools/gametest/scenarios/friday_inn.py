"""Friday night at the Inn: townsfolk walk to the Inn by their own schedules,
which each game runs from the shared calendar and session clock. Both games
must put the same people at the Inn."""
import time

from gametest import Failure, expect, until

NAME = "friday_inn"
TAGS = ("clock", "sync")
PLAYERS = 2
SETUP = "farm"


def run(session):
    session.connect()
    host, guest = session.host, session.guests[0]
    for g in session.all:
        g.cmd({"cmd": "calendar", "day": 4})   # Friday, Spring 5
    time.sleep(1)
    c = host.cmd({"cmd": "clock"})
    host.cmd({"cmd": "clock", "set": 20 * 3600 if c["clk"] < 20 * 3600 else c["clk"]})
    inn = lambda g: sorted(n for n, l in g.cmd({"cmd": "npc_where"})["at"].items() if l == "inn")
    try:
        until(lambda: inn(host) and inn(host) == inn(guest), "the same people at the Inn in both games", 30, step=1)
    except Failure:
        pass   # reported by the checks below
    print(f"    clocks: host {host.cmd({'cmd': 'clock'})['clk']}, farmhand {guest.cmd({'cmd': 'clock'})['clk']}")
    h = host.cmd({"cmd": "npc_where"})["at"]
    f = guest.cmd({"cmd": "npc_where"})["at"]
    inn_h = sorted(n for n, l in h.items() if l == "inn")
    inn_f = sorted(n for n, l in f.items() if l == "inn")
    diff = sorted(n for n in h if h[n] != f.get(n))
    print(f"    at the inn: host {inn_h}; farmhand {inn_f}; elsewhere differently: {diff}")
    expect(inn_h, "townsfolk are at the Inn on Friday night")
    expect(inn_h == inn_f, "both games put the same people at the Inn")
