"""Broken game messages from one guest, to everybody and to the host: both
other games stay online, nobody's gold or world changes, and the host's mine
depth takes only floors that exist (V11)."""
import time

from gametest import expect, expect_equal, expect_same_world

NAME = "fuzz_messages"
TAGS = ("fuzz",)
PLAYERS = 3
SETUP = "farm"
MANUAL = True

TYPES = ("hi p ps tm wreq wa wo wd wt nr ns ng gd gx gb gm gr mu md an id ic cg cd ix il "
         "kl kg kd kr wu mi zz").split()
FIELDS = ("a b c d e fh g gd gid h i id iv l m mode n o pz q r run s st t0 v w ws x y z "
          "bin shares day held ready total cal dup eaten pat").split()
VALUES = ("junk", -1, 10 ** 12, [], {}, [[1, "a"]], None, 0.5)


def run(session):
    session.connect()
    host, bad, other = session.all
    gold = [g.cmd({"cmd": "gold_get"}) for g in (host, other)]
    depth = host.state()["progress"]["depth"]
    for to in (-1, -2):
        for t in TYPES:
            bad.cmd({"cmd": "send_raw", "to": to, "d": {"t": t}})
            for value in VALUES:
                bad.cmd({"cmd": "send_raw", "to": to, "d": dict({f: value for f in FIELDS}, t=t)})
    time.sleep(3)
    for g, before in zip((host, other), gold):
        expect(g.state().get("online") and g.state().get("in_world"), f"{g.name} is still playing")
        expect_equal(g.cmd({"cmd": "gold_get"}), before, f"{g.name}'s gold did not change")
    expect_equal(host.state()["progress"]["depth"], depth, "the host's mine depth did not change")
    expect_same_world([host, other], "near", timeout=10)
    # A real floor still gets through.
    bad.cmd({"cmd": "send_raw", "to": -2, "d": {"t": "md", "l": 12}})
    host.wait(lambda s: s["progress"]["depth"] == 12, "a real floor to arrive", 15)
    expect(True, "a real floor is still taken")
