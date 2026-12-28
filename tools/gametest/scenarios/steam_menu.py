"""Steam in the menus, with a made-up friends list (no real Steam): a friend's
open farm is in the Join tab and can be joined, "Join Game" in Steam starts the
join by itself, and the host can invite without disturbing the session."""
import json
import time

from gametest import expect, expect_equal, until

NAME = "steam_menu"
TAGS = ("menu", "farmhand")
PLAYERS = 2
MODES = ["new", "title"]


def friend(addr, name, farm=None, locked=False, playing=True):
    return {"addr": addr, "name": name, "farm": farm, "locked": locked, "playing": playing}


def link(g):
    try:
        return json.loads((g.ipc / "link.json").read_text())
    except (OSError, ValueError):
        return {}


def control(g):
    return json.loads((g.ipc / "control.json").read_text())


def labels(g):
    page = g.cmd({"cmd": "ui_page"})
    return page["id"], page["labels"]


def shown(g, page, start):
    pid, rows = labels(g)
    return pid == page and any(r.startswith(start) for r in rows)


def run(session):
    host, guest = session.host, session.guests[0]
    host.cmd({"cmd": "session_host"})
    host.wait(lambda s: s.get("online"), "host online", 40)
    # The address stands in for the friend's Steam number.
    here = "127.0.0.1"

    # Nothing about Steam while it is not there.
    guest.cmd({"cmd": "ui_open", "page": "join"})
    until(lambda: shown(guest, "mp_join", "Add server"), "the Join tab", 15)
    expect("text:Steam is not connected." in labels(guest)[1], "the Friends section says that Steam is missing")

    # A friend opens a farm while the tab is open.
    steam = {"on": True, "join": "", "join_n": 0,
             "friends": [friend(here, "Alex", "Hazel Farm"), friend("steam:2", "Sam")]}
    guest.cmd({"cmd": "fake_steam", "steam": steam})
    until(lambda: shown(guest, "mp_join", "Alex - Hazel Farm"), "Alex's farm in the Join tab", 10)
    expect(not any(r.startswith("Sam") for r in labels(guest)[1]), "a friend without an open farm is not listed")
    guest.cmd({"cmd": "ui_tap", "label": "Back"})

    # "Join Game" in Steam while the companion has no Steam: a clear answer.
    guest.cmd({"cmd": "fake_steam", "steam": dict(steam, join="steam:76561197960287930", join_n=1)})
    until(lambda: "Steam is not connected" in link(guest).get("info_error", ""), "the answer that Steam is not connected", 20)
    expect_equal(link(guest)["info_addr"], "steam:76561197960287930", "asked for the friend's farm")
    time.sleep(1.5)  # the game reads the answer and shows its notice

    # The same for a farm that answers: the farmhand step opens by itself.
    guest.cmd({"cmd": "fake_steam", "steam": dict(steam, join=here, join_n=2)})
    until(lambda: any(r.startswith("Create farmhand") for r in labels(guest)[1]), "the farmhand step", 25)

    # The host invites: the request must not end or change the session. Friends
    # who are offline are there too, and the list stays open for the next one.
    host.cmd({"cmd": "fake_steam", "steam": dict(steam, friends=steam["friends"] + [dict(friend("steam:3", "Zoe", playing=False), online=False)])})
    host.cmd({"cmd": "ui_open", "page": "panel"})
    until(lambda: shown(host, "panel", "Invite friends"), "the invite button", 10)
    host.cmd({"cmd": "ui_tap", "label": "Invite friends"})
    until(lambda: shown(host, "steam_invite", "Zoe"), "the friends to invite", 10)
    host.cmd({"cmd": "ui_tap", "label": "Sam"})
    host.cmd({"cmd": "ui_tap", "label": "Zoe"})
    expect_equal(control(host)["addr"], "steam:3", "the helper is asked to invite")
    seen = []
    for _ in range(12):
        seen.append(host.state()["online"])
        expect(shown(host, "steam_invite", "Sam"), "the list stays")
    expect(all(seen), "still hosting after an invitation")

    # Only for invited friends, from now on.
    host.cmd({"cmd": "ui_escape"})
    until(lambda: labels(host)[0] == "panel", "back in the panel", 5)
    host.cmd({"cmd": "ui_tap", "label": "Settings"})
    until(lambda: shown(host, "farm_settings", "Who can join: Steam friends"), "the settings", 5)
    host.cmd({"cmd": "ui_tap", "label": "Who can join"})
    until(lambda: shown(host, "farm_settings", "Who can join: Invited only"), "the other choice", 5)
    expect_equal((control(host)["mode"], control(host)["access"]), ("access", "invite"), "the helper is told")

    # An invitation taken while playing: leave, and the join goes on at the title.
    host.cmd({"cmd": "ui_escape"})
    until(lambda: labels(host)[0] == "panel", "back in the panel", 5)
    host.cmd({"cmd": "ui_escape"})
    time.sleep(1)
    host.cmd({"cmd": "fake_steam", "steam": dict(steam, join="203.0.113.7", join_n=5)})
    until(lambda: labels(host)[0] == "leave_and_join", "the question", 10)
    expect_equal(host.state()["tick_errors"], {}, "no errors on the host")
    host.cmd({"cmd": "ui_tap", "label": "Leave and join"})
    until(lambda: labels(host)[0] == "contacting", "the join at the title", 60)
    expect(control(host)["addr"] == "203.0.113.7", "for that farm")
