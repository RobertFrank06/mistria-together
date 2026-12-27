"""Like building_guest_build, but the host stands in its house when the
farmhand presses "Build" on the farm: the farmhand still gets the finished
building (and loses the construction site) within about 20 s, not only with the
next morning's snapshot."""
from gametest import expect, teleport, until

NAME = "building_guest_build_host_away"
TAGS = ("items", "progress")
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
    teleport([host], "player_home", 100, 100)
    r = guest.cmd({"cmd": "build_press"})
    expect(r.get("found"), f"the guest has the site's table ({r})")
    expect(r.get("vetoed"), f"the guest's own Build did not run ({r})")
    expect(r.get("asked") == 1, f"the guest asked the host ({r})")
    until(lambda: host.cmd({"cmd": "site_state"})["coops"] == before["coops"] + 1,
          "the host has the finished building", 15)
    until(lambda: host.cmd({"cmd": "site_state"})["sites"] == 0, "the site is gone on the host", 15)
    after = host.cmd({"cmd": "site_state"})
    expect(after["coops"] == before["coops"] + 1, f"the host has exactly one new building ({after})")
    try:
        until(lambda: guest.cmd({"cmd": "site_state"})["coops"] == after["coops"],
              "the guest has the new building", 20)
    except Exception:
        pass
    st = guest.cmd({"cmd": "site_state"})
    expect(st["coops"] == after["coops"],
           f"the guest has the new building without waiting for the morning (guest {st}, host {after})")
    until(lambda: guest.cmd({"cmd": "site_state"})["sites"] == 0, "the site is gone on the guest", 15)
    dyns = guest.cmd({"cmd": "coops"})["dyns"]
    expect(len(dyns) == after["coops"] and all(d is not None for d in dyns), f"the guest's coop has its interior ({dyns})")
