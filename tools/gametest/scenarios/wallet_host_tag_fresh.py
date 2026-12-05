"""H3 of the 1.2.2 review (git history of REVIEW.md): the host's saved wallet mode must follow the current mode,
not the one in the tag that was loaded or written first."""
import json

from gametest import expect, until
from gametest.scenarios._wallet import setup_golds, expect_ledger_matches

NAME = "wallet_host_tag_fresh"
TAGS = ("wallet",)
PLAYERS = 2
SETUP = "farm"


def tag_wallet(host, ident, want):
    """Save, then read the tag's wallet mode once it says `want` (or give up
    and return what it says)."""
    host.cmd({"cmd": "save"})
    tag = host.data / "mod_data" / "mistria_together" / "saves" / f"{ident}.json"

    def mode():
        try:
            return json.loads(tag.read_text()).get("wallet")
        except (OSError, ValueError):
            return None

    try:
        until(lambda: mode() == want, f"the tag to say {want}", 10)
    except AssertionError:
        pass   # the expectation reports what it says
    return mode()


def run(session):
    session.connect()
    host = session.host
    setup_golds(session)
    ident = host.cmd({"cmd": "save_info"})["ident"]
    host.cmd({"cmd": "wallet", "mode": "shared", "now": True})
    until(lambda: host.cmd({"cmd": "ledger"})["mode"] == "shared", "the shared wallet", 10)
    expect(tag_wallet(host, ident, "shared") == "shared", "the saved tag says shared after switching to shared")
    host.cmd({"cmd": "wallet", "mode": "separate", "now": True})
    until(lambda: host.cmd({"cmd": "ledger"})["mode"] == "separate", "the separate wallet", 10)
    got = tag_wallet(host, ident, "separate")
    expect(got == "separate", f"the saved tag follows the switch back to separate (got {got})")
    expect_ledger_matches(session)
