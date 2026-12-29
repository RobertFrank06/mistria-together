"""A farmhand joins over a very slow line: the host's farm takes longer than the
ten seconds after which it is asked for again. It is sent once."""
import time

from gametest import RIG_PORT, expect_equal
from gametest.lagproxy import LagProxy

NAME = "lag_slow_join"
TAGS = ("sync",)
PLAYERS = 2
FPS = 60
SETUP = "farm"


def run(session):
    with LagProxy(int(RIG_PORT), delay=0.05, jitter=0.02, loss=0, rate=3500) as net:
        start = time.time()
        session.connect(addr=f"127.0.0.1:{net.port}", timeout=90)
        print(f"    joined after {time.time() - start:.0f} s")
        time.sleep(12)
        host, guest = session.host, session.guests[0]
        expect_equal(host.state()["sync"]["snaps"], 1, "one snapshot was sent")
        expect_equal(guest.state()["sync"]["applied"], 1, "and one applied")
