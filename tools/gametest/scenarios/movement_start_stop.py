"""A player who walks, stands and walks again is drawn as evenly as one who
never stops: no jump at the first step, no stutter while walking, and the copy
stands where the player stands."""
import json
import random
import time

from gametest import expect, until

NAME = "movement_start_stop"
TAGS = ("sync",)
PLAYERS = 2
SETUP = "farm"

STEP = 2.0      # pixels per frame, about a run
FRAMES = 45


def _trace(host):
    host.cmd({"cmd": "trace"})
    return json.loads((host.ipc / "dev_trace.json").read_text())["trace"]


def run(session):
    session.connect()
    host, guest = session.host, session.guests[0]
    rng = random.Random(4)
    jumps, frozen, moving = [], 0, 0
    for lap in range(10):
        # A pose is only repeated every half second while standing, so the
        # pause decides how the next start meets the playback.
        time.sleep(rng.uniform(0.5, 1.4))
        _trace(host)    # clear
        sign = 1 if lap % 2 == 0 else -1
        guest.cmd({"cmd": "move", "dx": STEP * sign, "dy": 0.0, "frames": FRAMES})
        time.sleep(FRAMES / 60 + 0.6)
        xs = [r[1] for r in _trace(host)]
        steps = [(b - a) * sign for a, b in zip(xs, xs[1:])]
        walk = [i for i, s in enumerate(steps) if s > 0.2 * STEP]
        expect(walk, f"lap {lap}: the host saw the walk")
        inside = steps[walk[0]:walk[-1] + 1]
        moving += len(inside)
        frozen += sum(1 for s in inside if s < 0.2 * STEP)
        jumps += [round(s, 1) for s in inside if s > 2 * STEP + 0.5 or s < -0.5]
    print(f"walked {moving} frames, frozen {frozen}, jumps {jumps}")
    expect(not jumps, f"no step over twice the walking speed ({jumps})")
    expect(frozen <= moving * 0.01, f"no stutter while walking ({frozen} of {moving} frames stood still)")
    until(lambda: abs(host.state()["peers"][0]["ghost"]["x"] - guest.state()["x"]) <= 1,
          "the copy stands where the player stands", 5)
