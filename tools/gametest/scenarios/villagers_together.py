"""Villagers follow the host's schedules in every game (MtStory.gml), so they are
in the same place, also when a game had picked another one."""
from gametest import expect_equal, until

NAME = "villagers_together"
TAGS = ("progress",)
PLAYERS = 2
SETUP = "farm"


def run(session):
    session.connect()
    host, guest = session.host, session.guests[0]
    until(lambda: guest.cmd({"cmd": "villagers"})["sched"] == host.cmd({"cmd": "villagers"})["sched"], "the same schedules", 30)
    s = host.cmd({"cmd": "villagers"})["sched"]
    # Somebody with the plain Monday, given the plain Tuesday (a villager must know a schedule).
    was = "Schedules/Spring Schedules/spring_monday"
    other = "Schedules/Spring Schedules/spring_tuesday"
    a = next(n for n in sorted(s, key=int) if s[n] == was)
    guest.cmd({"cmd": "villagers", "npc": int(a), "set": other})
    until(lambda: guest.cmd({"cmd": "villagers"})["sched"][a] == other, "the farmhand's game to have another one", 20)
    until(lambda: guest.cmd({"cmd": "villagers"})["sched"][a] == was, "the farmhand's game to go back to the host's schedule", 20)
    until(lambda: host.cmd({"cmd": "villagers"})["at"] == guest.cmd({"cmd": "villagers"})["at"], "every villager in the same place", 60)
    expect_equal(host.cmd({"cmd": "villagers"})["sched"], s, "the host's own did not change")
