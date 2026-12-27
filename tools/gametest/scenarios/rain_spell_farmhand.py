"""A farmhand's own Summon Rain is not taken back by the host's next time message."""
import time

from gametest import expect

NAME = "rain_spell_farmhand"
TAGS = ("sync",)
PLAYERS = 2
SETUP = "farm"


def run(session):
    session.connect()
    host, guest = session.host, session.guests[0]
    dry = guest.cmd({"cmd": "weather_now"})["w"]
    guest.cmd({"cmd": "rain_spell"})
    wet = guest.cmd({"cmd": "weather_now"})["w"]
    expect(wet != dry, "it rains")
    time.sleep(4)
    expect(guest.cmd({"cmd": "weather_now"})["w"] == wet, "and still does after some of the host's messages")
    farm = guest.state()["loc"]
    guest.cmd({"cmd": "tp", "room": "player_home", "x": 100, "y": 100})
    guest.wait(lambda s: s.get("loc") != farm, "the farmhand leaves the room", 30)
    time.sleep(2)
    expect(guest.cmd({"cmd": "weather_now"})["w"] == host.cmd({"cmd": "weather_now"})["w"], "then it has the host's weather again")
