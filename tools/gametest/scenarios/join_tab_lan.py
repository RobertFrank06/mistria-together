"""UI: a guest's Join tab lists the host under Nearby within seconds; picking
it reaches the farmhand step, and Create farmhand joins."""
from gametest import expect, until

NAME = "join_tab_lan"
TAGS = ("menu",)
QUICK = True
PLAYERS = 2
MODES = ["new", "title"]


def page(g):
    return g.cmd({"cmd": "ui_page"})


def wait_page(g, pid, timeout=8):
    until(lambda: page(g)["id"] == pid, f"page {pid}", timeout)
    return page(g)


def run(session):
    host, guest = session.host, session.guests[0]
    host.cmd({"cmd": "session_host"})
    host.wait(lambda s: s.get("online"), "host online", 40)
    farm = host.cmd({"cmd": "save_info"})["name"] + " Farm"
    guest.cmd({"cmd": "ui_open", "page": "join"})
    wait_page(guest, "mp_join")
    until(lambda: any(l.startswith(farm[:14]) for l in page(guest)["labels"]), "the host listed under Nearby", 8)
    label = next(l for l in page(guest)["labels"] if l.startswith(farm[:14]))
    expect("1/8" in label, f"the row shows the players ({label})")
    guest.cmd({"cmd": "ui_tap", "label": label})
    p = wait_page(guest, "farmhand_step", 20)
    expect("Create farmhand" in p["labels"], f"the farmhand step ({p['labels']})")
    guest.cmd({"cmd": "ui_tap", "label": "Create farmhand"})
    wait_page(guest, "input:Name your farmhand")
    guest.cmd({"cmd": "ui_type", "text": "Mia"})
    guest.wait(lambda s: s.get("in_world") and s.get("online") and (s.get("sync") or {}).get("adopted"),
               "the guest joined through the screens", 90)
    expect(guest.cmd({"cmd": "save_info"})["name"] == "Mia", "as the farmhand it named")
