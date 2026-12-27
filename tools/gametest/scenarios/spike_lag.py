"""How the other player's walk looks over worse and worse connections (run by
name). For each: frames stood still in mid-walk, and jumps over twice the pace."""
import json
import time

from gametest import RIG_PORT
from gametest.lagproxy import LagProxy

NAME = "spike_lag"
TAGS = ("spike",)
PLAYERS = 2
SETUP = "farm"
NETS = [("good", .02, .01, .0), ("usual", .04, .03, .01), ("wifi", .05, .08, .02), ("bad", .08, .15, .05), ("awful", .12, .25, .08)]


def walk(host, guest, dx=1.0, frames=240):
    """The host's drawn steps of the farmhand's walk, frame by frame."""
    host.cmd({"cmd": "trace"})
    guest.cmd({"cmd": "move", "dx": dx, "dy": 0.0, "frames": frames})
    time.sleep(frames / 60 + 2.5)
    host.cmd({"cmd": "trace"})
    rows = json.loads((host.ipc / "dev_trace.json").read_text())["trace"]
    xs = [r[1] for r in rows]
    steps = [abs(b - a) for a, b in zip(xs, xs[1:])]
    while steps and steps[0] == 0:
        steps.pop(0)
    while steps and steps[-1] == 0:
        steps.pop()
    return steps[15:-15]


def judge(steps, pace):
    still = sum(1 for s in steps if s < 0.25 * pace)
    jumps = sum(1 for s in steps if s > 2 * pace)
    return {"frames": len(steps), "still": still, "jumps": jumps, "largest": round(max(steps or [0]) / pace, 1)}


def zigzag(host, guest):
    """Six quick turns: jumps, and how far past the turning points it was drawn."""
    x0 = guest.state()["x"]
    host.cmd({"cmd": "trace"})
    for i in range(6):
        guest.cmd({"cmd": "move", "dx": 1.5 if i % 2 == 0 else -1.5, "dy": 0.0, "frames": 24})
        time.sleep(0.42)
    time.sleep(2.5)
    host.cmd({"cmd": "trace"})
    xs = [r[1] for r in json.loads((host.ipc / "dev_trace.json").read_text())["trace"]]
    steps = [abs(b - a) for a, b in zip(xs, xs[1:])]
    return {"jumps": sum(1 for s in steps if s > 3), "largest": round(max(steps or [0]) / 1.5, 1),
            "drawn from/to": (round(min(xs) - x0, 1), round(max(xs) - x0, 1)), "ends off by": round(abs(xs[-1] - guest.state()["x"]), 1)}


def run(session):
    with LagProxy(int(RIG_PORT), 0, 0, 0) as net:
        session.connect(addr=f"127.0.0.1:{net.port}")
        host, guest = session.host, session.guests[0]
        time.sleep(3)
        for name, net.delay, net.jitter, net.loss in NETS:
            time.sleep(3)
            for turn in (1.0, -1.0):
                steps = walk(host, guest, turn)
                print(f"    {name:6} {judge(steps, 1.0)}, ping {host.state()['peers'][0]['ping']}", flush=True)
            print(f"    {name:6} turning: {zigzag(host, guest)}", flush=True)
        print(f"    packets passed {net.passed}, lost {net.lost}")
