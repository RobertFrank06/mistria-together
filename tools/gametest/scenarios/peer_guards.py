"""R6, R7, R9: host-only messages from another player are ignored, a farmhand
already playing is refused a second time, and a player who left is forgotten."""
import time

from gametest import expect, expect_equal, until
from gametest.scenarios._wallet import ledger

NAME = "peer_guards"
TAGS = ("farmhand", "items")
PLAYERS = 3
SETUP = "farm"


def tagged(game):
    return [i for i in game.cmd({"cmd": "items_near"})["items"] if i["gid"]]


def run(session):
    session.connect()
    host, first, second = session.host, session.guests[0], session.guests[1]

    # R6: only the host may say a dropped item is gone.
    host.cmd({"cmd": "drop"})
    until(lambda: tagged(second) and tagged(host), "the dropped item to be tagged")
    gid = tagged(second)[0]["gid"]
    first.cmd({"cmd": "send_raw", "d": {"t": "ix", "gid": gid, "by": -5}})
    time.sleep(1.5)
    expect(any(i["gid"] == gid for i in tagged(second)), "another guest's 'item gone' is ignored")

    # R9: a player who leaves is forgotten by the wallet.
    until(lambda: len(ledger(host)["peers"]) == 2, "both farmhands known", 10)
    fhid = second.cmd({"cmd": "ledger"})["fhid"]
    second.cmd({"cmd": "session_off"})
    second.wait(lambda s: not s.get("online"), "second guest offline", 20)
    until(lambda: len(ledger(host)["peers"]) == 1, "the host forgets the player who left", 10)
    expect_equal(len(ledger(host)["peers"]), 1, "only the player still here is mapped")

    # R7: the same farmhand as one already playing is refused.
    taken = first.cmd({"cmd": "ledger"})["fhid"]
    expect(taken != fhid, "the two farmhands have their own ids")
    second.cmd({"cmd": "set_fhid", "fhid": taken})
    second.cmd({"cmd": "session_join", "addr": "127.0.0.1"})
    until(lambda: "already playing" in second.log(), "the second copy is told it is already playing", 30)
    second.wait(lambda s: not s.get("online"), "and leaves the session", 20)
    expect(first.state().get("online"), "the first one keeps playing")

    # R7: the same running game reconnecting before the host has noticed that
    # its old connection died is not a second copy.
    led = ledger(host)
    key = next(k for k, v in led["peers"].items() if v == taken)
    run = (led.get("runs") or {}).get(key, "")
    peers = host.cmd({"cmd": "hello_as", "id": 200, "fh": taken, "run": run})["peers"]
    expect(peers.get("200") == taken, "the same game is accepted under its new number")
    expect(key not in peers, "and its old number is forgotten")
