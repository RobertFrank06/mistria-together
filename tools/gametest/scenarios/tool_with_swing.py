"""What the other player holds changes together with its movements: poses are
drawn a little late, and the tool has to wait as long (drawing review 7)."""
import json
import time

from gametest import expect

NAME = "tool_with_swing"
TAGS = ("sync",)
PLAYERS = 2
SETUP = "farm"


def trace(g):
    g.cmd({"cmd": "trace"})
    return json.loads((g.ipc / "dev_trace.json").read_text())["trace"]


def run(session):
    session.connect()
    host, guest = session.host, session.guests[0]
    guest.cmd({"cmd": "give", "item": "pick_axe_gold", "hold": True})
    time.sleep(2)
    trace(host), trace(guest)
    for _ in range(3):
        guest.cmd({"cmd": "key", "key": "UseToolCharged", "frames": 3})
        time.sleep(1.4)
    expect(not guest.state().get("tick_errors"), f"nothing fails while it swings ({guest.state().get('tick_errors')})")
    seen, own = trace(host), trace(guest)
    pairs = {(row[6], row[7]) for row in own}
    swings = {a for a, att in pairs if att != "-1"}
    print(f"    the farmhand's own: {sorted(pairs, key=str)}")
    expect(swings, "the farmhand swung a tool")
    drawn = [(row[3], row[5]) for row in seen]
    expect(any(a in swings for a, _ in drawn), "the host saw the swings")
    wrong = [p for p in drawn if p not in pairs]
    print(f"    drawn with the wrong thing in hand: {len(wrong)} of {len(drawn)} frames ({sorted(set(wrong), key=str)})")
    expect(len(wrong) <= 3, "the tool is there for the whole swing, and only then")
