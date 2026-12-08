"""X48: the host's Summon Rain cast away from the farm does not water the guest's farm."""
import time

from gametest import FARM_ROOM, FARM_X, FARM_Y, expect

NAME = "rain_spell_local"
TAGS = ("sync",)
PLAYERS = 2
SETUP = "farm"


def run(session):
    session.connect()
    host, guest = session.host, session.guests[0]
    farm_loc = host.state().get("loc")
    host.cmd({"cmd": "till", "x": 100, "y": 100})
    time.sleep(2)
    cell = lambda g: g.cmd({"cmd": "farm_cell", "x": 100, "y": 100})
    expect(not cell(guest)["wet"] and not cell(host)["wet"], "the soil starts dry on both")
    host.cmd({"cmd": "tp", "room": "player_home", "x": 100, "y": 100})
    host.wait(lambda s: s.get("loc") != farm_loc, "the host in its house", 30)
    host.cmd({"cmd": "rain_spell"})
    time.sleep(8)
    expect(not cell(guest)["wet"], "the guest's farm stays dry")
    expect(not cell(host)["wet"], "the host's farm stays dry")
