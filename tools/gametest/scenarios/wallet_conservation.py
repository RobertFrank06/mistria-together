"""N1: gold is never created or destroyed by joining, leaving, switching the
wallet or reloading. The host's ledger is the only record (DESIGN.md section 6)."""
from gametest import expect, expect_equal, until
from gametest.scenarios._wallet import gold, held_gold, ledger, total_gold, wait_gold

NAME = "wallet_conservation"
TAGS = ("wallet",)
PLAYERS = 2
HOSTING = {"wallet": "separate"}
SETUP = "farm"


def leave(guest):
    guest.cmd({"cmd": "session_off"})
    guest.wait(lambda s: not s.get("online"), "guest offline", 20)


def rejoin(guest):
    guest.cmd({"cmd": "session_join", "addr": "127.0.0.1"})
    guest.wait(lambda s: s.get("online"), "guest back", 40)
    guest.wait(lambda s: (s.get("sync") or {}).get("adopted"), "world adopted", 40)


def check(session, online, what, total=1500):
    """`online`: the guests in the session, or None when a farmhand is away in
    separate mode (its gold is then only in the ledger, not held by anyone)."""
    until(lambda: total_gold(session) == total, f"ledger total {total} ({what})", 10)
    expect_equal(total_gold(session), total, f"{what}: the ledger holds all the farm's gold")
    if online is None:
        return
    if online:
        until(lambda: held_gold(session, online) == total, f"players hold {total} ({what})", 10)
    expect_equal(held_gold(session, online), total, f"{what}: the players hold exactly that")


def run(session):
    session.connect()
    host, guest = session.host, session.guests[0]
    host.cmd({"cmd": "gold", "set": 1000})
    guest.cmd({"cmd": "gold", "set": 500})
    until(lambda: len((ledger(host).get("farmhands") or {})) == 1
          and list(ledger(host)["farmhands"].values())[0].get("gold") == 500,
          "the host's ledger has the guest at 500", 10)
    check(session, [guest], "separate")

    host.cmd({"cmd": "wallet", "mode": "shared", "now": True})
    expect(wait_gold(guest, 1500), f"guest sees the shared 1500 ({gold(guest)})")
    check(session, [guest], "switched to shared")

    leave(guest)
    check(session, [], "guest left during shared")
    rejoin(guest)
    expect(wait_gold(guest, 1500), f"guest sees the shared 1500 after rejoining ({gold(guest)})")
    check(session, [guest], "guest back during shared")

    # Switch back to separate while the guest is away: it still gets its share.
    leave(guest)
    host.cmd({"cmd": "wallet", "mode": "separate", "now": True})
    expect(wait_gold(host, 750), f"host keeps half ({gold(host)})")
    check(session, None, "switched to separate with the guest offline")
    rejoin(guest)
    expect(wait_gold(guest, 750), f"the offline guest got its share on rejoining ({gold(guest)})")
    check(session, [guest], "guest back after the switch")

    # Reload both games: the ledger is in the host's save.
    guest.cmd({"cmd": "gold", "add": 50})
    until(lambda: total_gold(session) == 1550, "the guest's earning reached the ledger", 10)
    host.cmd({"cmd": "save"})
    guest.cmd({"cmd": "save"})
    leave(guest)
    for g in (guest, host):
        g.cmd({"cmd": "quit_to_title"})
        g.wait(lambda s: s.get("title"), "back at the title", 60)
    host.cmd({"cmd": "title_load"})
    host.wait(lambda s: s.get("in_world"), "host loaded its farm", 60)
    host.cmd({"cmd": "session_host", **session.hosting})
    host.wait(lambda s: s.get("online"), "host online again", 40)
    guest.cmd({"cmd": "title_join", "addr": "127.0.0.1", "name": ""})
    guest.wait(lambda s: s.get("in_world") and s.get("online") and (s.get("sync") or {}).get("adopted"),
               "guest rejoined from the title", 90)
    expect(wait_gold(host, 750), f"host still has 750 after the reload ({gold(host)})")
    expect(wait_gold(guest, 800), f"guest has 800 after the reload ({gold(guest)})")
    check(session, [guest], "after reloading both games", 1550)
