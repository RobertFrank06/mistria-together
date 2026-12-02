#!/usr/bin/env python3
"""Automated game test suite. See AGENTS.md, "The test rig and scenarios".

  tools/gametest.py list [--tag T] [--quick]
  tools/gametest.py run [name ...] [--jobs N] [--tag T] [--quick] [--keep]
                        [--players N] [--timeout S] [--retries N] [--no-install]
"""
import argparse
import importlib
import os
import pkgutil
import re
import subprocess
import sys
import threading
import time
from pathlib import Path

sys.path.insert(0, str(Path(__file__).resolve().parent))
import gametest as gt  # noqa: E402
import gametest.scenarios as scen_pkg  # noqa: E402


def load_all():
    out = {}
    for m in pkgutil.iter_modules(scen_pkg.__path__):
        if m.name.startswith("_"):
            continue
        mod = importlib.import_module(f"gametest.scenarios.{m.name}")
        out[getattr(mod, "NAME", m.name)] = mod
    return out


def select(scenarios, a):
    """The scenario names a run or list asks for, in a stable order."""
    names = list(a.names) if getattr(a, "names", None) else sorted(
        n for n, m in scenarios.items() if not getattr(m, "MANUAL", False))
    if a.tag:
        names = [n for n in names if a.tag in getattr(scenarios.get(n), "TAGS", ())]
    if a.quick:
        names = [n for n in names if getattr(scenarios.get(n), "QUICK", False)]
    return names


def run_one(scenarios, n, a):
    """Run one scenario in this process, with retries. Returns True, False or "skip"."""
    ok = gt.run_scenario(scenarios[n], a.players, a.keep, a.timeout)
    for attempt in range(a.retries):
        if ok:
            break
        print(f"== {n}: failed, retrying (attempt {attempt + 2} of {a.retries + 1})")
        ok = gt.run_scenario(scenarios[n], a.players, a.keep, a.timeout)
        if ok:
            print(f"== {n}: PASSED ON RETRY (a flaky scenario, or a slow start)")
    return ok


SUMMARY = re.compile(r"(\d+) assertions ok, (\d+) failed")


def run_parallel(names, a):
    """Run scenarios in `a.jobs` worker slots, each scenario in its own child
    process with MT_WORKER=<slot> (own instance names and ports). Output of a
    scenario is printed in one piece when it finishes. Returns
    {name: (ok, seconds, passed_assertions, failed_assertions)}."""
    queue = list(names)
    lock = threading.Lock()
    results = {}
    logs = gt.RIG / "logs"
    logs.mkdir(parents=True, exist_ok=True)

    def worker(slot):
        while True:
            with lock:
                if not queue:
                    return
                n = queue.pop(0)
            cmd = [sys.executable, str(Path(__file__).resolve()), "run", n, "--no-install",
                   "--retries", str(a.retries), "--timeout", str(a.timeout)]
            if a.players:
                cmd += ["--players", str(a.players)]
            if a.keep:
                cmd.append("--keep")
            env = dict(os.environ, MT_WORKER=str(slot))
            started = time.time()
            r = subprocess.run(cmd, env=env, capture_output=True, text=True)
            secs = time.time() - started
            out = r.stdout + r.stderr
            (logs / f"{n}.log").write_text(out)
            m = SUMMARY.findall(out)
            p, f = (int(m[-1][0]), int(m[-1][1])) if m else (0, 0)
            with lock:
                results[n] = ("skip" if r.returncode == 3 else r.returncode == 0, secs, p, f)
                # Drop the per-run summary lines; the parent prints its own.
                body = "\n".join(line for line in out.splitlines()
                                 if not SUMMARY.search(line) and not line.startswith(("  FAILED ", "  SKIPPED "))
                                 and not re.match(r"^\d+/\d+ scenarios passed", line)).rstrip()
                print(f"[w{slot}] {body}\n", flush=True)

    threads = [threading.Thread(target=worker, args=(slot,)) for slot in range(1, a.jobs + 1)]
    for t in threads:
        t.start()
    for t in threads:
        t.join()
    return results


def main():
    ap = argparse.ArgumentParser()
    sub = ap.add_subparsers(dest="what", required=True)
    ls = sub.add_parser("list")
    ls.add_argument("--tag", help="only scenarios with this tag")
    ls.add_argument("--quick", action="store_true", help="only the quick tier")
    r = sub.add_parser("run")
    r.add_argument("names", nargs="*")
    r.add_argument("--keep", action="store_true", help="leave instances running afterwards")
    r.add_argument("--players", type=int, default=0)
    r.add_argument("--timeout", type=int, default=90)
    r.add_argument("--no-install", action="store_true")
    r.add_argument("--jobs", "-j", type=int, default=1,
                   help="run this many scenarios at once (each with its own instances and ports)")
    r.add_argument("--tag", help="only scenarios with this tag (menu, night, wallet, items, ...)")
    r.add_argument("--quick", action="store_true",
                   help="only the quick tier: one or two scenarios per area")
    r.add_argument("--retries", type=int, default=1,
                   help="run a failed scenario again this many times (default 1): the rig is "
                        "timing-sensitive and a real failure fails every attempt")
    a = ap.parse_args()

    scenarios = load_all()
    if a.what == "list":
        a.names = []
        for name in select(scenarios, a):
            tags = ",".join(getattr(scenarios[name], "TAGS", ()))
            quick = " quick" if getattr(scenarios[name], "QUICK", False) else ""
            print(f"{name:34} {tags}{quick}")
        return 0

    missing = [n for n in a.names if n not in scenarios]
    if missing:
        print(f"unknown scenario(s): {missing}")
        return 2
    names = select(scenarios, a)
    if not names:
        print("no scenarios selected")
        return 2
    gt.RIG.mkdir(parents=True, exist_ok=True)
    if not a.no_install:
        print("installing mod into the rig ...")
        r = subprocess.run([str(gt.RIG_SH), "install"], env=dict(os.environ, MT_RIG=str(gt.RIG)),
                           capture_output=True, text=True, timeout=900)
        if r.returncode != 0:
            print(r.stdout[-2000:], r.stderr[-2000:])
            return 2
    suite_started = time.time()
    if a.jobs > 1 and len(names) > 1:
        print(f"running {len(names)} scenarios, {a.jobs} at a time (logs in {gt.RIG / 'logs'})")
        results = run_parallel(names, a)
        passed = sum(v[2] for v in results.values())
        failed_asserts = sum(v[3] for v in results.values())
    else:
        results = {}
        for n in names:
            started = time.time()
            ok = run_one(scenarios, n, a)
            results[n] = (ok, time.time() - started, 0, 0)
        passed, failed_asserts = gt._report["passed"], gt._report["failed"]
    failed = [n for n, v in results.items() if not v[0]]
    skipped = [n for n, v in results.items() if v[0] == "skip"]
    if len(results) > 1:
        print("\nslowest scenarios:")
        for n, v in sorted(results.items(), key=lambda kv: -kv[1][1])[:10]:
            print(f"  {v[1]:6.0f}s  {n}")
        print(f"total {time.time() - suite_started:.0f}s")
    print(f"\n{len(results) - len(failed) - len(skipped)}/{len(results)} scenarios passed,"
          f" {len(skipped)} skipped; {passed} assertions ok, {failed_asserts} failed")
    for n in skipped:
        print(f"  SKIPPED {n} (tested nothing)")
    for n in failed:
        print(f"  FAILED {n}")
    if failed:
        return 1
    return 3 if skipped and len(skipped) == len(results) else 0


if __name__ == "__main__":
    sys.exit(main())
