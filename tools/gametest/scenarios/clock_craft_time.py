"""What takes its time to make moves the clock for everyone, whoever makes it; the others
go on playing. Never past midnight."""
from gametest import expect, until
from gametest.scenarios._clock import clk, full, wait_close

NAME = "clock_craft_time"
TAGS = ("clock",)
PLAYERS = 2
SETUP = "farm"
HOUR = 3600


def run(session):
    session.connect()
    host, guest = session.host, session.guests[0]
    wait_close(host, guest, 150, "the clocks to settle after connecting")
    for maker in (guest, host):
        before = full(host)["st"]
        maker.cmd({"cmd": "clock", "jump": clk(maker) + 2 * HOUR})
        until(lambda: full(host)["st"] >= before + 2 * HOUR, "two hours have passed on the host", 10)
        after = full(host)["st"]
        expect(after - before < 2 * HOUR + 900, f"and not more ({before} -> {after})")
        wait_close(host, guest, 150, "both clocks")
        expect(not any(g.state()["paused"] for g in session.all), "nobody was stopped by it")
    host.cmd({"cmd": "clock", "set": 23 * HOUR})
    wait_close(host, guest, 150, "eleven at night for both")
    guest.cmd({"cmd": "clock", "jump": clk(guest) + 3 * HOUR})
    until(lambda: full(host)["st"] >= 24 * HOUR, "midnight", 10)
    expect(full(host)["st"] < 24 * HOUR + 900, "not past midnight")
