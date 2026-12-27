"""M8 of the 1.2.2 review (git history of REVIEW.md): a farmhand save that travelled without its mark (cloud sync,
a copied folder) is refused as before, and can be adopted on purpose: a backup
is made, the host's world is loaded and the save is marked again."""
import json
import time

from gametest import dismiss_customization, expect, join_farmhand, settle, until

NAME = "farmhand_adopt_copy"
TAGS = ("farmhand",)
PLAYERS = 2
MODES = ["new", "title"]


def role(tag):
    """The role in a save's sidecar, or None while it is not (fully) there."""
    try:
        return json.loads(tag.read_text()).get("role")
    except (OSError, ValueError):
        return None


def run(session):
    host, guest = session.host, session.guests[0]
    host.cmd({"cmd": "session_host"})
    host.wait(lambda s: s.get("online"), "host online", 40)
    join_farmhand(session, guest, "Mia")
    dismiss_customization(guest)
    settle(guest, 30)
    ident = guest.cmd({"cmd": "save_info"})["ident"]
    guest.cmd({"cmd": "save"})
    mod_data = guest.data / "mod_data" / "mistria_together"
    tag = mod_data / "saves" / f"{ident}.json"
    until(lambda: role(tag) == "farmhand", "the save to be marked", 20)
    expect(tag.exists(), "the farmhand save is marked")
    # The save travels without its mark.
    guest.cmd({"cmd": "quit_to_title"})
    guest.wait(lambda s: s.get("title"), "guest back at the title", 60)
    tag.unlink()
    time.sleep(0.5)
    # A normal join is refused: it looks like a solo save of this farm.
    guest.cmd({"cmd": "title_join", "addr": "127.0.0.1", "name": "Mia"})
    time.sleep(5)   # nothing must happen: no join
    expect(not guest.state().get("online") and not guest.state().get("in_world"),
           "an unmarked save is refused by a normal join")
    # Adopting it on purpose works.
    guest.cmd({"cmd": "title_join", "addr": "127.0.0.1", "name": "Mia", "adopt": True})
    guest.wait(lambda s: s.get("in_world"), "guest in the world", 90)
    guest.wait(lambda s: s.get("online") and (s.get("sync") or {}).get("adopted"), "guest online with the host's world", 90)
    backups = list((mod_data / "backups").glob("adopted_*"))
    expect(len(backups) >= 1, f"a backup of the save was made first ({[b.name for b in backups]})")
    dismiss_customization(guest)
    guest.cmd({"cmd": "save"})
    until(lambda: role(tag) == "farmhand", "the save to be marked again", 20)
    expect(tag.exists() and json.loads(tag.read_text()).get("role") == "farmhand", "the save is marked as a farmhand again")

    # N8: the same save, now with a host tag (this player once hosted a copy
    # of the farm). Adopting it must still make it a farmhand.
    guest.cmd({"cmd": "quit_to_title"})
    guest.wait(lambda s: s.get("title"), "guest back at the title", 60)
    tag.write_text(json.dumps({"v": 1, "role": "host", "farm_id": str(ident), "farm_name": "Copy", "host_name": "Mia",
                               "wallet": "separate", "mines": False,
                               "hk": "key", "farmhands": {"f1": {"gold": 700, "name": "Bo"}}}))
    time.sleep(1)
    guest.cmd({"cmd": "title_join", "addr": "127.0.0.1", "name": "Mia", "adopt": True})
    guest.wait(lambda s: s.get("in_world"), "guest in the world (host-tagged copy)", 90)
    guest.wait(lambda s: s.get("online") and (s.get("sync") or {}).get("adopted"),
               "a host-tagged copy is adopted and joins", 90)
    guest.cmd({"cmd": "save"})
    until(lambda: role(tag) == "farmhand", "the host-tagged copy to be marked", 20)
    expect(json.loads(tag.read_text()).get("role") == "farmhand", "the host-tagged copy is a farmhand now")
    # The farm it once hosted can be put back: its farmhands' gold and key.
    tags = [json.loads(t.read_text()) for t in (mod_data / "backups").glob("adopted_*.tag.json")]
    expect(any(t.get("hk") == "key" and t["farmhands"]["f1"]["gold"] == 700 for t in tags),
           f"the host tag is backed up next to the save ({len(tags)})")
    # W3: adopted copies are tracked for pruning (newest 3 kept per save).
    index = json.loads((mod_data / "backups" / "index.json").read_text())
    tracked = [n for names in index.values() for n in names]
    expect(len(tracked) == 2 and all((mod_data / "backups" / n).exists() for n in tracked),
           f"both adopted copies are kept and tracked ({tracked})")
