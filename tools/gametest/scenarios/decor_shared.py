"""Wallpaper a guest puts up in the house is on the host's wall too, and the other way
round, also when the other player is somewhere else."""
from gametest import animals_ready, expect, until

NAME = "decor_shared"
TAGS = ("progress",)
PLAYERS = 2


def run(session):
    session.connect()
    host, guest = session.host, session.guests[0]
    animals_ready(session.all)     # and with them the rooms, as they were sent
    first = guest.cmd({"cmd": "decor"})
    expect(first["room"] == "player_home", f"the guest is in the house ({first['room']})")
    new = guest.cmd({"cmd": "decor", "use": True})["wallpaper"]
    expect(new != first["wallpaper"], "a new wallpaper")
    until(lambda: host.cmd({"cmd": "decor"})["wallpaper"] == new, "the host has it", 10)
    back = host.cmd({"cmd": "decor", "use": True})["wallpaper"]
    until(lambda: guest.cmd({"cmd": "decor"})["wallpaper"] == back, "the guest has the host's", 10)
    expect(host.cmd({"cmd": "decor"})["wallpaper"] == back, "and the host keeps it")
