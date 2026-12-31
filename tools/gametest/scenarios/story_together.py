"""The story and the town's quests are played together (MtStory.gml): a scene one
player starts plays for everyone beside it, a quest moves on for all, and a newcomer
starts where the farm is without the old scenes. (Who is elsewhere: story_apart.)"""
from gametest import expect, settle, teleport, until

NAME = "story_together"
TAGS = ("progress", "scene")
PLAYERS = 2
SETUP = "farm"
PAST = "repair_the_mill_pt_1"
SCENES = ("lost_and_found", "repair_the_inn_pt_1")


def st(g):
    return g.cmd({"cmd": "story_state"})


def run(session):
    host, guest = session.host, session.guests[0]
    host.cmd({"cmd": "scene_mark", "id": PAST})
    host.cmd({"cmd": "quest_start", "id": "repair_the_inn"})
    session.connect()
    until(lambda: st(guest)["ready"], "the farmhand to take over the story", 30)
    s = st(guest)
    expect(PAST in s["seen"], "a scene of the farm's past counts as seen")
    expect(s["quests"].get("repair_the_inn") == 0, "the farm's quest is in the farmhand's log")
    expect(s["enabled"] == st(host)["enabled"], "the farmhand is in the story like the host")
    for starter, other, scene in ((host, guest, SCENES[0]), (guest, host, SCENES[1])):
        until(lambda: not st(starter)["running"] and not st(other)["running"], "nobody in a scene", 20)
        teleport(session.all, "farm", 800, 800)
        starter.cmd({"cmd": "scene_play", "id": scene})
        until(lambda: st(other)["running"] == scene, f"{scene} to play for {other.name} too", 20)
        for g in (starter, other):
            until(lambda: g.cmd({"cmd": "opening_skip"}) is not None and not st(g)["running"], f"the scene to end for {g.name}", 40)
            expect(scene in st(g)["seen"], f"{g.name} has seen it")
        for g in (starter, other):
            settle(g, 30)       # closes what the scene left open, as a player would
    host.cmd({"cmd": "quest_start", "id": "repair_the_mill"})
    until(lambda: st(guest)["quests"].get("repair_the_mill") == 0, "a new quest to be everyone's", 20)
    until(lambda: st(guest)["board"] == st(host)["board"], "one request board", 20)
    guest.cmd({"cmd": "quest_done", "id": "repair_the_mill"})
    until(lambda: st(host)["quests"].get("repair_the_mill") == -1, "the farmhand's finished quest to be done for the host", 20)
