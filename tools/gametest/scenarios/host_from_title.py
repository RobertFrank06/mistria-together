"""UI: host from the title's Host tab. Pick the farm: its money is shared
unless switched to separate. Set a password in Host settings, Play: the game loads that farm and hosts it
with those settings, and its tag keeps them for next time."""
import json
import time

from gametest import expect, until

NAME = "host_from_title"
TAGS = ("menu",)
PLAYERS = 1


def page(g):
    return g.cmd({"cmd": "ui_page"})


def wait_page(g, pid, timeout=8):
    until(lambda: page(g)["id"] == pid, f"page {pid}", timeout)
    return page(g)


def run(session):
    g = session.host
    ident = g.cmd({"cmd": "save_info"})["ident"]
    farm = g.cmd({"cmd": "save_info"})["name"] + " Farm"
    g.cmd({"cmd": "save"})
    g.cmd({"cmd": "quit_to_title"})
    g.wait(lambda s: s.get("title"), "back at the title", 60)
    time.sleep(2)
    g.cmd({"cmd": "ui_open", "page": "host"})
    p = wait_page(g, "mp_host")
    expect(any(l.startswith(farm) for l in p["labels"]), f"the Host tab lists the farm ({p['labels']})")
    g.cmd({"cmd": "ui_tap", "label": farm})
    p = wait_page(g, "host_settings")
    expect("Money: shared" in p["labels"] and "Password: None" in p["labels"] and "Play" in p["labels"],
           f"Host settings ({p['labels']})")
    g.cmd({"cmd": "ui_tap", "label": "Money: shared"})
    p = wait_page(g, "host_settings")
    expect("Money: separate" in p["labels"], "the money switches to separate")
    g.cmd({"cmd": "ui_tap", "label": "Password: None"})
    wait_page(g, "input:Password for this farm")
    g.cmd({"cmd": "ui_type", "text": "pw1"})
    p = wait_page(g, "host_settings")
    expect("Password: Set" in p["labels"], "the password is set")
    g.cmd({"cmd": "ui_tap", "label": "Play"})
    g.wait(lambda s: s.get("in_world") and s.get("online"), "the farm loaded and hosting", 90)
    expect(g.cmd({"cmd": "save_info"})["ident"] == ident, "the chosen farm was loaded")
    until(lambda: g.state().get("money", {}).get("mode") == "separate", "the money is separate", 10)
    link = json.loads((g.ipc / "link.json").read_text())
    expect(link.get("mode") == "host", "the companion hosts")
    g.cmd({"cmd": "save"})
    time.sleep(1)
    tag = json.loads((g.data / "mod_data" / "mistria_together" / "saves" / f"{ident}.json").read_text())
    expect(tag.get("wallet") == "separate" and tag.get("password") == "pw1" and "wallet_next" not in tag,
           f"the farm's tag keeps both for next time ({ {k: tag.get(k) for k in ('wallet', 'password', 'wallet_next')} })")
