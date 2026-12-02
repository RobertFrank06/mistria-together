"""A new farmhand who joins a shared-wallet farm gets its permanent id in the
save tag on its very first save, and the host's ledger lists it (with no gold
of its own: the shared wallet is the farm's gold). Replaces the 1.2.2 H2 check
of a put-aside `personal` balance, which the ledger removed (N1)."""
import json
import time

from gametest import dismiss_customization, expect, join_farmhand, until
from gametest.scenarios._wallet import ledger, expect_ledger_matches

NAME = "wallet_first_day_tag"
TAGS = ("wallet",)
PLAYERS = 2
MODES = ["new", "title"]


def run(session):
    host, guest = session.host, session.guests[0]
    host.cmd({"cmd": "menu", "action": "host"})
    host.wait(lambda s: s.get("online"), "host online", 40)
    host.cmd({"cmd": "gold", "set": 1000})
    host.cmd({"cmd": "wallet", "mode": "shared", "now": True})
    join_farmhand(session, guest, "Mia")
    dismiss_customization(guest)
    time.sleep(3)
    ident = guest.cmd({"cmd": "save_info"})["ident"]
    guest.cmd({"cmd": "save"})
    time.sleep(2)
    tag = guest.data / "mod_data" / "mistria_together" / "saves" / f"{ident}.json"
    expect(tag.exists(), "the farmhand save has a tag")
    data = json.loads(tag.read_text())
    expect(bool(data.get("fhid")), f"the first save has the farmhand id ({data})")
    expect("personal" not in data, "and no put-aside gold")
    until(lambda: data["fhid"] in (ledger(host).get("farmhands") or {}), "the host's ledger lists the farmhand", 10)
    expect(ledger(host)["farmhands"][data["fhid"]].get("gold") == 0, "with no gold of its own in a shared wallet")
    expect_ledger_matches(session)
