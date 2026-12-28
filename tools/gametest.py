#!/usr/bin/env python3
"""Automated game test suite. See AGENTS.md, "The test rig and scenarios".

  tools/gametest.py list [--tag T] [--quick]
  tools/gametest.py run [name ...] [--jobs N] [--tag T] [--quick] [--changed [REV]]
                        [--failed] [--list] [--cold] [--keep] [--players N]
                        [--timeout S] [--retries N] [--no-install] [--reinstall]
"""
import argparse
import hashlib
import importlib
import json
import os
import pkgutil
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
        names = [n for n in names if set(a.tag).intersection(getattr(scenarios.get(n), "TAGS", ()))]
    if a.quick:
        names = [n for n in names if getattr(scenarios.get(n), "QUICK", False)]
    return names


def run_one(scenarios, n, a, pool):
    """Run one scenario in this process, with retries. Returns True, False or "skip"."""
    ok = gt.run_scenario(scenarios[n], a.players, a.keep, a.timeout, pool)
    for attempt in range(a.retries):
        if ok:
            break
        # A failed scenario's games were stopped, so a retry boots new ones.
        print(f"== {n}: failed, retrying (attempt {attempt + 2} of {a.retries + 1})")
        ok = gt.run_scenario(scenarios[n], a.players, a.keep, a.timeout, pool)
        if ok:
            print(f"== {n}: PASSED ON RETRY (a flaky scenario, or a slow start)")
    return ok


def run_timed(scenarios, n, a, pool):
    """run_one plus its duration and assertion counts."""
    before = dict(gt._report)
    started = time.time()
    ok = run_one(scenarios, n, a, pool)
    return (ok, time.time() - started,
            gt._report["passed"] - before["passed"], gt._report["failed"] - before["failed"])


RESULT = "@@result "


def serve(scenarios, a):
    """A parallel worker: run the scenarios named on stdin, one per line, with
    one pool of warm games, and report each as a RESULT line."""
    pool = None if a.cold or a.keep else gt.Pool()
    try:
        for line in sys.stdin:
            n = line.strip()
            r = run_timed(scenarios, n, a, pool)
            print(RESULT + json.dumps(r), flush=True)
    finally:
        if pool:
            pool.close()
    return 0


def run_parallel(names, a):
    """Run scenarios in `a.jobs` worker processes (MT_WORKER=<slot>: own
    instance names and ports). Each worker takes the next scenario when it is
    free. Output of a scenario is printed in one piece when it finishes.
    Returns {name: (ok, seconds, passed_assertions, failed_assertions)}."""
    queue = list(names)
    lock = threading.Lock()
    results = {}
    logs = gt.RIG / "logs"
    logs.mkdir(parents=True, exist_ok=True)

    def worker(slot):
        cmd = [sys.executable, "-u", str(Path(__file__).resolve()), "worker",
               "--retries", str(a.retries), "--timeout", str(a.timeout), "--players", str(a.players)]
        for flag in ("keep", "cold"):
            if getattr(a, flag):
                cmd.append(f"--{flag}")
        child = subprocess.Popen(cmd, env=dict(os.environ, MT_WORKER=str(slot)), text=True,
                                 stdin=subprocess.PIPE, stdout=subprocess.PIPE, stderr=subprocess.STDOUT)
        while True:
            with lock:
                if not queue:
                    break
                n = queue.pop(0)
            lines, result = [], (False, 0.0, 0, 0)
            try:
                child.stdin.write(n + "\n")
                child.stdin.flush()
                for line in child.stdout:
                    if line.startswith(RESULT):
                        result = tuple(json.loads(line[len(RESULT):]))
                        break
                    lines.append(line)
            except OSError as e:
                lines.append(f"    ERROR: worker {slot} died: {e}\n")
            out = "".join(lines)
            (logs / f"{n}.log").write_text(out)
            with lock:
                results[n] = result
                print(f"[w{slot}] {out.rstrip()}\n", flush=True)
            if child.poll() is not None:
                break
        child.stdin.close()
        child.wait()

    threads = [threading.Thread(target=worker, args=(slot,)) for slot in range(1, a.jobs + 1)]
    for t in threads:
        t.start()
    for t in threads:
        t.join()
    for n in queue:
        results[n] = (False, 0.0, 0, 0)
    return results


# Which scenario tags cover a source file (run --changed). Files not listed
# only get the quick tier.
COVERS = {
    "MtMoney.gml": ("wallet",),
    "MtFarm.gml": ("farmhand",),
    "MtBag.gml": ("farmhand", "items"),
    "MtNight.gml": ("night",),
    "MtWorld.gml": ("clock", "scene", "progress"),
    "MtSync.gml": ("sync", "scene"),
    "MtItems.gml": ("items",),
    "MtMines.gml": ("mines",),
    "MtMonsters.gml": ("mines",),
    "MtStory.gml": ("progress", "scene"),
    "MtCouple.gml": ("night", "progress"),
    "MtProgress.gml": ("progress",),
    "MtRanch.gml": ("progress",),
    "MtPlayers.gml": ("scene", "smoke"),
    "MtMenu.gml": ("menu",),
    "MtScreen.gml": ("menu",),
    "MtUi.gml": ("menu",),
    "MtNet.gml": ("sync", "smoke"),
    "MtIpc.gml": ("sync", "smoke"),
    "MtBoot.gml": ("smoke", "menu"),
    "client.rs": ("sync", "farmhand"),
    "steam.rs": ("menu",),
    "hub.rs": ("sync", "farmhand"),
    "blob.rs": ("sync",),
    "lan.rs": ("menu",),
    "bridge.rs": ("sync", "menu"),
    "report.rs": ("menu",),
    "main.rs": ("smoke", "menu"),
    "lib.rs": ("sync", "smoke"),
    "proto.rs": ("sync", "farmhand"),
    "install.rs": ("menu",),
    "paths.rs": ("menu", "farmhand"),
    "MtDev.gml": ("smoke", "sync"),
}


def changed_files(base):
    git = ["git", "-C", str(gt.REPO)]
    out = subprocess.run(git + ["diff", "--name-only", base], capture_output=True, text=True, check=True).stdout
    out += subprocess.run(git + ["ls-files", "--others", "--exclude-standard"],
                          capture_output=True, text=True, check=True).stdout
    return sorted(set(out.split()))


def affected(scenarios, base):
    """Scenarios worth running for the changes since `base`: the quick tier,
    changed scenario files, and the areas the changed sources cover."""
    tags, names = set(), set()
    files = changed_files(base)
    by_module = {m.__name__.rsplit(".", 1)[-1]: n for n, m in scenarios.items()}
    for f in files:
        path = Path(f)
        tags.update(COVERS.get(path.name, ()))
        if path.parent.name == "scenarios" and path.stem in by_module:
            names.add(by_module[path.stem])
    if not any(f.startswith(("mod/", "companion/", "tools/gametest", "tools/rig")) for f in files):
        return names
    for n, m in scenarios.items():
        if not getattr(m, "MANUAL", False) and (getattr(m, "QUICK", False)
                                                 or tags.intersection(getattr(m, "TAGS", ()))):
            names.add(n)
    return names


def code_key():
    """The code a scenario tests: the mod, the companion, the rig and the game."""
    h = hashlib.sha256()
    files = [gt.REPO / "Cargo.lock", gt.REPO / "companion/Cargo.toml", gt.REPO / "tools/rig.sh"]
    for folder, kind in (("mod", "*"), ("companion/src", "*.rs"), ("tools/gametest", "*.py")):
        files += [f for f in (gt.REPO / folder).rglob(kind) if f.is_file() and f.parent.name != "scenarios"]
    # Helpers shared by scenarios.
    files += (gt.REPO / "tools/gametest/scenarios").glob("_*.py")
    for f in sorted(files):
        h.update(str(f.relative_to(gt.REPO)).encode() + b"\0" + f.read_bytes())
    game = gt.RIG / "home/.local/share/Steam/steamapps/common/Fields of Mistria/assets.bak.zip"
    h.update(str(game.stat().st_size if game.exists() else 0).encode())
    return h.hexdigest()


def scenario_key(module, code):
    return hashlib.sha256(code.encode() + Path(module.__file__).read_bytes()).hexdigest()


def install_key():
    """What `rig.sh install` depends on: the mod's files and the game copy."""
    h = hashlib.sha256()
    for f in sorted((gt.REPO / "mod").rglob("*")):
        if f.is_file():
            h.update(str(f.relative_to(gt.REPO)).encode() + b"\0" + f.read_bytes())
    game = gt.RIG / "home/.local/share/Steam/steamapps/common/Fields of Mistria"
    for f in (game / "assets.zip", game / "mods/mt/manifest.toml"):
        st = f.stat() if f.exists() else None
        h.update(f"{f.name}:{st.st_size if st else 0}:{st.st_mtime_ns if st else 0}".encode())
    return h.hexdigest()


def leftover_companions():
    """Process ids of rig companions and rig games that are still running (a
    killed run leaves them behind; a companion's folder lock makes every later
    join fail, and a game holds about 2 GB, enough to make the next boots
    swap and time out)."""
    want = f"daemon\0--data-dir\0{gt.RIG}/".encode()
    game = f"XDG_DATA_HOME={gt.RIG}/".encode()
    found = []
    for proc in Path("/proc").glob("[0-9]*"):
        try:
            if want in (proc / "cmdline").read_bytes():
                found.append(int(proc.name))
            elif (proc / "comm").read_text().strip() == "FieldsOfMistria" and \
                    any(e.startswith(game) for e in (proc / "environ").read_bytes().split(b"\0")):
                found.append(int(proc.name))
        except OSError:
            continue
    return found


def install(force):
    """Install the mod into the rig unless it is already there."""
    stamp = gt.RIG / "installed.sha256"
    if not force and stamp.exists() and stamp.read_text() == install_key():
        print("rig already has this mod (--reinstall to force)")
        return True
    print("installing mod into the rig ...")
    stamp.unlink(missing_ok=True)
    r = subprocess.run([str(gt.RIG_SH), "install"], env=dict(os.environ, MT_RIG=str(gt.RIG)),
                       capture_output=True, text=True, timeout=900)
    if r.returncode != 0:
        print(r.stdout[-2000:], r.stderr[-2000:])
        return False
    stamp.write_text(install_key())
    return True


def main():
    ap = argparse.ArgumentParser()
    sub = ap.add_subparsers(dest="what", required=True)
    ls = sub.add_parser("list")
    ls.add_argument("--tag", action="append", help="only scenarios with this tag; repeatable")
    ls.add_argument("--quick", action="store_true", help="only the quick tier")
    r = sub.add_parser("run")
    r.add_argument("names", nargs="*")
    w = sub.add_parser("worker")  # internal: one parallel worker of `run --jobs`
    for p in (r, w):
        p.add_argument("--keep", action="store_true", help="leave instances running afterwards")
        p.add_argument("--players", type=int, default=0)
        p.add_argument("--timeout", type=int, default=90)
        p.add_argument("--cold", action="store_true",
                       help="boot new games for every scenario instead of reusing them")
        p.add_argument("--retries", type=int, default=1,
                       help="run a failed scenario again this many times (default 1): the rig is "
                            "timing-sensitive and a real failure fails every attempt")
    r.add_argument("--no-install", action="store_true")
    r.add_argument("--reinstall", action="store_true", help="install even if nothing changed")
    r.add_argument("--jobs", "-j", type=int, default=1,
                   help="run this many scenarios at once; each game needs about 2 GB of memory")
    r.add_argument("--tag", action="append", help="only scenarios with this tag; repeatable")
    r.add_argument("--quick", action="store_true",
                   help="only the quick tier: one or two scenarios per area")
    r.add_argument("--changed", nargs="?", const="HEAD", metavar="REV",
                   help="the scenarios covering what changed since REV (default: uncommitted changes)")
    r.add_argument("--failed", action="store_true", help="the scenarios that failed in the last run")
    r.add_argument("--missing", action="store_true",
                   help="leave out what has already passed with exactly this code")
    r.add_argument("--list", action="store_true", help="show what would run, and stop")
    r.add_argument("--shuffle", type=int, metavar="SEED",
                   help="random order within each group of warm games, to find state one scenario leaves for the next")
    a = ap.parse_args()

    scenarios = load_all()
    if a.what == "list":
        a.names = []
        for name in select(scenarios, a):
            tags = ",".join(getattr(scenarios[name], "TAGS", ()))
            quick = " quick" if getattr(scenarios[name], "QUICK", False) else ""
            print(f"{name:34} {tags}{quick}")
        return 0

    if a.what == "worker":
        return serve(scenarios, a)

    missing = [n for n in a.names if n not in scenarios]
    if missing:
        print(f"unknown scenario(s): {missing}")
        return 2
    names = select(scenarios, a)
    last_failed = gt.RIG / "last-failed.json"
    if a.failed:
        names = [n for n in json.loads(last_failed.read_text()) if n in scenarios] if last_failed.exists() else []
    if a.changed:
        wanted = affected(scenarios, a.changed)
        names = [n for n in names if n in wanted]
    code, done_file = code_key(), gt.RIG / "passed.json"
    keys = {n: scenario_key(scenarios[n], code) for n in names}
    if a.missing:
        done = json.loads(done_file.read_text()) if done_file.exists() else {}
        left = [n for n in names if done.get(n) != keys[n]]
        print(f"{len(names) - len(left)} of {len(names)} have already passed with this code")
        names = left
    order = {}
    if a.shuffle is not None:
        import random
        shuffled = list(names)
        random.Random(a.shuffle).shuffle(shuffled)
        order = {n: f"{i:04d}" for i, n in enumerate(shuffled)}
    # Scenarios with the same number of players share warm games. One-player
    # scenarios run after the two-player ones (both games boot together at the
    # start instead of the second after a one-player scenario) and before the
    # three-player ones; the pool keeps the second game meanwhile.
    names.sort(key=lambda n: (getattr(scenarios[n], "FRESH", False), getattr(scenarios[n], "CUSTOMIZE", False),
                              {1: 2.5}.get(getattr(scenarios[n], "PLAYERS", 2), getattr(scenarios[n], "PLAYERS", 2)),
                              order.get(n, n) if a.shuffle is not None else n))
    if a.list:
        print("\n".join(names))
        return 0
    if not names:
        print("no scenarios selected")
        return 0 if a.changed or a.failed or a.missing else 2
    gt.RIG.mkdir(parents=True, exist_ok=True)
    stale = leftover_companions()
    if stale:
        print(f"rig games or companions are still running (pid {', '.join(map(str, stale))}): "
              "another run is going, or one was killed. If none is going: tools/rig.sh stop")
        return 2
    if not a.no_install and not install(a.reinstall):
        return 2
    suite_started = time.time()
    if a.jobs > 1 and len(names) > 1:
        print(f"running {len(names)} scenarios, {a.jobs} at a time (logs in {gt.RIG / 'logs'})")
        results = run_parallel(names, a)
    else:
        results = {}
        pool = None if a.cold or a.keep else gt.Pool()
        try:
            for n in names:
                results[n] = run_timed(scenarios, n, a, pool)
        finally:
            if pool:
                pool.close()
    passed = sum(v[2] for v in results.values())
    failed_asserts = sum(v[3] for v in results.values())
    failed = [n for n, v in results.items() if not v[0]]
    last_failed.write_text(json.dumps(failed))
    # Only if nothing was edited meanwhile.
    if code_key() == code:
        done = json.loads(done_file.read_text()) if done_file.exists() else {}
        for n, v in results.items():
            if v[0] is True:
                done[n] = keys[n]
            elif not v[0]:
                done.pop(n, None)
        done_file.write_text(json.dumps(done))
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
