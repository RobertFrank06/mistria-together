"""Helpers for the wallet scenarios."""
import time


def gold(g):
    return g.cmd({"cmd": "gold_get"})["gold"]


def setup_golds(session, host_gold=1000, guest_gold=500):
    session.host.cmd({"cmd": "gold", "set": host_gold})
    session.guests[0].cmd({"cmd": "gold", "set": guest_gold})
    # The guest reports its gold to the host's ledger.
    deadline = time.time() + 10
    while time.time() < deadline:
        fh = session.host.cmd({"cmd": "ledger"}).get("farmhands") or {}
        if any(f.get("gold") == guest_gold for f in fh.values()):
            return
        time.sleep(0.3)


def wait_gold(g, value, what="", timeout=10):
    deadline = time.time() + timeout
    while time.time() < deadline:
        if gold(g) == value:
            return True
        time.sleep(0.3)
    return False


def ledger(host):
    """The host's wallet ledger: {mode, gold, farmhands: {fhid: {gold, name}}}."""
    return host.cmd({"cmd": "ledger"})


def total_gold(session):
    """All gold of the farm as the host's ledger records it: the host's own (or
    the shared balance) plus every farmhand's ledger balance, online or not."""
    led = ledger(session.host)
    return led["gold"] + sum(f.get("gold", 0) for f in (led.get("farmhands") or {}).values())


def held_gold(session, online):
    """Gold the players actually hold: shared counts once, separate adds up."""
    led = ledger(session.host)
    if led["mode"] == "shared":
        return gold(session.host)
    return gold(session.host) + sum(gold(g) for g in online)


def expect_ledger_matches(session, timeout=10):
    """T-b: with every farmhand online, the gold players hold equals the
    host's ledger total (nothing created, nothing lost)."""
    from gametest import expect, until
    online = [g for g in session.guests if g.state().get("online")]
    try:
        until(lambda: held_gold(session, online) == total_gold(session), "ledger and held gold agree", timeout)
    except Exception:
        pass
    held, total = held_gold(session, online), total_gold(session)
    expect(held == total, f"the ledger total equals the gold players hold ({total} == {held})")


def bin_baselined(games, timeout=15):
    """Wait until every game's storage scan knows the bin (its first pass), so
    a change put in after this is seen as a change."""
    from gametest import until
    until(lambda: all(g.cmd({"cmd": "bin_info"})["known"] for g in games),
          "the storage scan to know the bin", timeout)


def both_ship(session, each):
    """Host and farmhand each put `each` turnips into the bin: half of it is each one's."""
    from gametest import until
    session.host.cmd({"cmd": "bin_put", "count": each})
    one = bin_same(session.all)
    session.guests[0].cmd({"cmd": "bin_put", "count": each})
    until(lambda: all(g.cmd({"cmd": "bin_value"})["value"] == 2 * one for g in session.all), "both halves in the bin", 15)
    return 2 * one


def bin_same(games, timeout=15):
    """Wait until every game sees the same, non-empty bin; returns its value."""
    from gametest import until
    vals = lambda: [g.cmd({"cmd": "bin_value"})["value"] for g in games]
    until(lambda: vals()[0] > 0 and len(set(vals())) == 1, "the same bin in every game", timeout)
    return vals()[0]
