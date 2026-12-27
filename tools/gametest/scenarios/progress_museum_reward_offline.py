"""A museum set a farmhand completed while cut off rewards the others once it is back."""
from gametest import expect, expect_equal, until

NAME = "progress_museum_reward_offline"
TAGS = ("progress",)
PLAYERS = 2
SETUP = "farm"


def run(session):
    session.connect()
    host, guest = session.host, session.guests[0]
    museum = host.state()["progress"]["museum"]
    before = host.cmd({"cmd": "inv_total"})["total"]
    guest.cmd({"cmd": "session_off"})
    host.wait(lambda s: len(s.get("peers", [])) == 0, "guest gone", 20)
    r = guest.cmd({"cmd": "donate_set"})
    expect(r["donated"] > 0, f"the farmhand donated a whole set ({r['donated']} items)")
    guest.cmd({"cmd": "session_join", "addr": "127.0.0.1"})
    guest.wait(lambda s: (s.get("sync") or {}).get("adopted"), "back on the farm", 60)
    host.wait(lambda s: s["progress"]["museum"] == museum + r["donated"], "the host to have the set", 30)
    until(lambda: host.cmd({"cmd": "inv_total"})["total"] > before, "the host to receive the set's reward", 10)
    once = host.cmd({"cmd": "inv_total"})["total"]
    # Another return tells the same list again: no second reward.
    guest.cmd({"cmd": "session_off"})
    host.wait(lambda s: len(s.get("peers", [])) == 0, "guest gone again", 20)
    guest.cmd({"cmd": "session_join", "addr": "127.0.0.1"})
    guest.wait(lambda s: (s.get("sync") or {}).get("adopted"), "back once more", 60)
    host.settle() if hasattr(host, "settle") else None
    expect_equal(host.cmd({"cmd": "inv_total"})["total"], once, "the reward came once")
