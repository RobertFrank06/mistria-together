"""X55: a guest presses "Build" on a construction site whose materials are in. Only
the host finishes a building, so the request goes to the host: it builds, and the site
is gone on both. (Without the routing the guest is refused and the site stays.)"""
import time

from gametest import expect, until

NAME = "building_guest_build"
TAGS = ("progress",)
PLAYERS = 2
SETUP = "farm"


def run(session):
    host, guest = session.host, session.guests[0]
    placed = host.cmd({"cmd": "site_place"})
    expect(placed.get("full"), f"the host's site has its materials ({placed})")
    before = host.cmd({"cmd": "site_state"})
    expect(before["sites"] == 1 and before["full"] == 1, f"one full site on the host ({before})")
    session.connect()
    until(lambda: guest.cmd({"cmd": "site_state"})["full"] == 1,
          "the guest has the full construction site", 40)
    r = guest.cmd({"cmd": "build_press"})
    expect(r.get("found"), f"the guest has the site's table ({r})")
    expect(r.get("vetoed"), f"the guest's own Build did not run ({r})")
    expect(r.get("asked") == 1, f"the guest asked the host ({r})")
    until(lambda: host.cmd({"cmd": "site_state"})["coops"] == before["coops"] + 1,
          "the host has the finished building", 15)
    until(lambda: host.cmd({"cmd": "site_state"})["sites"] == 0, "the site is gone on the host", 15)
    until(lambda: guest.cmd({"cmd": "site_state"})["sites"] == 0, "the site is gone on the guest", 15)
    time.sleep(2)
    after = host.cmd({"cmd": "site_state"})
    expect(after["coops"] == before["coops"] + 1, f"the host has exactly one new building ({after})")
    # The finished building reaches the guest the same day (a fresh snapshot).
    until(lambda: guest.cmd({"cmd": "site_state"})["coops"] == after["coops"],
          "the guest has the new building without waiting for the morning", 30)
    dyns = guest.cmd({"cmd": "coops"})["dyns"]
    expect(len(dyns) == after["coops"] and all(d is not None for d in dyns), f"the guest's coop has its interior ({dyns})")
