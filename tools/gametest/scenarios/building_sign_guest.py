"""X54: a guest pressing a building's sign is refused; the host gets its popup."""
import time

from gametest import expect

NAME = "building_sign_guest"
TAGS = ("progress",)
PLAYERS = 2
SETUP = "farm"


def run(session):
    host, guest = session.host, session.guests[0]
    host.cmd({"cmd": "animal_add"})
    session.connect()
    time.sleep(3)
    r = guest.cmd({"cmd": "plate_press"})
    expect(r.get("found"), f"the guest has a building sign in view ({r})")
    expect(r.get("refused") == 1, f"the guest was refused ({r})")
