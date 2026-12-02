"""H3 of the 1.2.2 review (git history of REVIEW.md): the host's saved wallet mode must follow the current mode,
not the one in the tag that was loaded or written first."""
import json
import time

from gametest import expect
from gametest.scenarios._wallet import setup_golds, expect_ledger_matches

NAME = "wallet_host_tag_fresh"
TAGS = ("wallet",)
PLAYERS = 2
SETUP = "farm"


def tag_wallet(host, ident):
    host.cmd({"cmd": "save"})
    time.sleep(2)
    tag = host.data / "mod_data" / "mistria_together" / "saves" / f"{ident}.json"
    return json.loads(tag.read_text()).get("wallet")


def run(session):
    session.connect()
    host = session.host
    setup_golds(session)
    ident = host.cmd({"cmd": "save_info"})["ident"]
    host.cmd({"cmd": "wallet", "mode": "shared", "now": True})
    time.sleep(2)
    expect(tag_wallet(host, ident) == "shared", "the saved tag says shared after switching to shared")
    host.cmd({"cmd": "wallet", "mode": "separate", "now": True})
    time.sleep(2)
    got = tag_wallet(host, ident)
    expect(got == "separate", f"the saved tag follows the switch back to separate (got {got})")
    expect_ledger_matches(session)
