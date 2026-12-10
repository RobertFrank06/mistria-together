"""A mount is personal and not drawn for the others (MECHANICS.md, Horse /
mount: Gap, known). The host rides on the farm; the farmhand's game shows
the host in the riding pose, without the mount: no game message carries
one."""
from gametest import expect, until

NAME = "mount_not_shared"
TAGS = ("farmhand",)
PLAYERS = 2
SETUP = "farm"


def run(session):
    session.connect()
    host, guest = session.host, session.guests[0]
    m = host.cmd({"cmd": "mount", "give": True})
    expect(m["has"] and m["can"], f"the host has a mount and may ride here ({m})")
    host.cmd({"cmd": "key", "key": "Ride", "frames": 2})
    until(lambda: host.cmd({"cmd": "mount"})["mounted"], "the host rides", 10)
    ride = host.cmd({"cmd": "mount"})["ride_anim"]

    def ghost():
        p = guest.state()["peers"]
        return p[0]["ghost"] if p and p[0].get("ghost") else None

    until(lambda: (ghost() or {}).get("anim") == ride, "the farmhand sees the riding pose", 10)
    f = guest.cmd({"cmd": "mount"})
    print(f"    host mounted, farmhand sees {ghost()}, farmhand's own mount {f}")
    expect(not f["mounted"], "the farmhand does not ride")
