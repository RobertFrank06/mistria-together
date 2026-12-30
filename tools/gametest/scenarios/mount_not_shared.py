"""A mount is the rider's own, and drawn for the others (MECHANICS.md, Horse /
mount; decision 3). The host rides on the farm: the farmhand's copy of the host
shows the riding pose and the mount's sprite (`mn` in `ps`, `mf` in the pose).
The farmhand does not ride."""
import time

from gametest import expect, until

NAME = "mount_not_shared"
TAGS = ("farmhand",)
PLAYERS = 2
SETUP = "farm"


def ride(g, on):
    """Press Ride, again if the last press came while still getting on or off."""
    pressed = [0]

    def done():
        if g.cmd({"cmd": "mount"})["mounted"] == on:
            return True
        if time.time() - pressed[0] > 1.5:
            g.cmd({"cmd": "key", "key": "Ride", "frames": 2})
            pressed[0] = time.time()
        return False
    until(done, "the host rides" if on else "the host gets off", 10)


def run(session):
    session.connect()
    host, guest = session.host, session.guests[0]
    m = host.cmd({"cmd": "mount", "give": True})
    expect(m["has"] and m["can"], f"the host has a mount and may ride here ({m})")
    ride(host, True)
    pose = host.cmd({"cmd": "mount"})["ride_anim"]

    def ghost():
        p = guest.state()["peers"]
        return p[0]["ghost"] if p and p[0].get("ghost") else None

    until(lambda: (ghost() or {}).get("anim") == pose, "the farmhand sees the riding pose", 10)
    until(lambda: (ghost() or {}).get("mount"), "the farmhand sees the mount under the host", 10)
    # In its own colour, with what it wears.
    host.cmd({"cmd": "mount", "dress": True})
    until(lambda: (ghost() or {}).get("coat") and ghost()["saddle"], "the farmhand sees its colour and what it wears", 10)
    f = guest.cmd({"cmd": "mount"})
    print(f"    host mounted, farmhand sees {ghost()}, farmhand's own mount {f}")
    expect(not f["mounted"], "the farmhand does not ride")
    ride(host, False)
    until(lambda: not (ghost() or {}).get("mount"), "the mount is gone from the farmhand's copy of the host", 10)
