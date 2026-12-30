"""X54: a guest pressing a building's sign is refused; the host gets its popup, but not
while somebody is inside (it could remove the building around them)."""
import time

from gametest import expect
from gametest.scenarios.parked_items_overnight import enter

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
    enter(guest, host.cmd({"cmd": "coops"})["dyns"][0])
    time.sleep(1)
    r = host.cmd({"cmd": "plate_press"})
    expect(r.get("refused") == 1, f"the host too, while the guest is inside ({r})")
