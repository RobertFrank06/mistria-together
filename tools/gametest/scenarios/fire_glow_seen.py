"""Fire Breath is drawn for the other player: while the caster breathes fire
the pose carries `fg` and the other game gives the caster's copy the glow the
caster's own game shows (`par.blend`), and picture-only flame puffs leave it. Cast in a room with nothing to burn, so
no item popups interrupt. The glow ends with the spell."""
import time

from gametest import expect, until

NAME = "fire_glow_seen"
TAGS = ("farmhand",)
PLAYERS = 2
SETUP = "farm"


def glow(host):
    peers = host.state().get("peers", [])
    g = peers[0].get("ghost") if peers else None
    return bool((g or {}).get("glow"))


def puffs(host):
    peers = host.state().get("peers", [])
    g = peers[0].get("ghost") if peers else None
    return (g or {}).get("puffs", 0)


def run(session):
    session.connect()
    host, guest = session.host, session.guests[0]
    expect(not glow(host), "no glow on the farmhand's copy before the spell")
    s = guest.cmd({"cmd": "spell", "name": "fire_breath"})
    expect(s["cast"] and not s["error"], f"the farmhand breathes fire ({s})")
    until(lambda: glow(host), "the host to see the farmhand glow", 10)
    until(lambda: puffs(host) > 0, "the host to see flame puffs leave the farmhand", 10)
    # The breath ends: the farmhand's own game stops glowing, and so must the copy
    # (the timer is set here: a rig game can stall it while a popup pauses it).
    guest.cmd({"cmd": "fire_time", "set": 0})
    until(lambda: not glow(host), "the glow to end with the spell", 15)
    until(lambda: puffs(host) == 0, "the puffs to go out", 10)
    expect(not glow(host), "no glow after the spell")
