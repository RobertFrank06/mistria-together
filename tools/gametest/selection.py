"""Which scenarios a change calls for, and which have already passed with the code as it is.

A scenario depends on the mod, the companion, the rig, the helper files it imports and the
dev commands it uses. A new dev command or a change in a helper calls only for the
scenarios that use it."""
import ast
import functools
import hashlib
import re
import subprocess
from pathlib import Path

import gametest as gt

SCENARIOS = gt.REPO / "tools/gametest/scenarios"
DEV = "mod/mt/gml/MtDev.gml"

# Which scenario tags cover a source file (run --changed). Files not listed
# only get the quick tier.
COVERS = {
    "MtMoney.gml": ("wallet",),
    "MtFarm.gml": ("farmhand",),
    "MtBag.gml": ("farmhand", "items"),
    "MtNight.gml": ("night",),
    "MtMap.gml": ("menu",),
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


def git(*args):
    return subprocess.run(["git", "-C", str(gt.REPO), *args], capture_output=True, text=True, check=True).stdout


def changed_files(base):
    return sorted({*git("diff", "--name-only", base).split(), *git("ls-files", "--others", "--exclude-standard").split()})


def dev_commands(text):
    """MtDev.gml as {command: its code}, and under "" all the rest."""
    parts, names = {"": ""}, [""]
    for line in text.splitlines(keepends=True):
        case = re.match(r'        case "(\w+)":', line)
        if case:
            # `case "a": case "b":` one under the other share what follows.
            names = [*names, case[1]] if names != [""] and not any(parts[n].strip() for n in names) else [case[1]]
            parts.update({n: parts.get(n, "") for n in names})
        elif re.match(r"        (default:|\})|\S", line):
            names = [""]
        for n in names:
            if not case:
                parts[n] += line
    return parts


@functools.cache
def uses(path):
    """The helper files a scenario file imports, directly or not, itself included, and
    every text in them that could be the name of a dev command."""
    files, words, todo = set(), set(), [Path(path)]
    while todo:
        f = todo.pop()
        if f in files:
            continue
        files.add(f)
        for node in ast.walk(ast.parse(f.read_text())):
            if isinstance(node, ast.Constant) and isinstance(node.value, str):
                words.add(node.value)
            elif isinstance(node, ast.ImportFrom) and (node.module or "").startswith("gametest.scenarios"):
                rest = node.module.split(".")[2:]
                todo += [SCENARIOS / f"{n}.py" for n in (rest or [x.name for x in node.names]) if (SCENARIOS / f"{n}.py").exists()]
    return files, words


def scenario_uses(module):
    used = [uses(f) for f in (module.__file__, gt.__file__, *(SCENARIOS / f"{n}.py" for n in getattr(module, "PARTS", ())))]
    own = set().union(*(f for f, _ in used)) - {Path(gt.__file__)}      # that one is hashed for all
    return own, set().union(*(w for _, w in used))


def affected(scenarios, base):
    """The scenarios worth running for the changes since `base`: the quick tier, those whose
    own files or dev commands changed, and the areas the changed sources cover."""
    files = changed_files(base)
    tags = {t for f in files if f != DEV for t in COVERS.get(Path(f).name, ())}
    commands = set()
    if DEV in files:
        try:
            old = dev_commands(git("show", f"{base}:{DEV}"))
        except subprocess.CalledProcessError:
            old = {}
        new = dev_commands((gt.REPO / DEV).read_text())
        commands = {c for c in {*old, *new} if old.get(c) != new.get(c)}
        if "" in commands:
            tags.update(COVERS["MtDev.gml"])
    changed = {gt.REPO / f for f in files}
    sources = any(f.startswith(("mod/", "companion/", "tools/gametest.py", "tools/gametest/__init__", "tools/rig")) for f in files)
    names = set()
    for n, m in scenarios.items():
        own, words = scenario_uses(m)
        if Path(m.__file__) in changed:
            names.add(n)
        elif not getattr(m, "MANUAL", False) and (own & changed or words & commands or tags.intersection(getattr(m, "TAGS", ()))
                                                  or sources and getattr(m, "QUICK", False)):
            names.add(n)
    return names


def keys(scenarios, names):
    """{scenario: a hash of all it depends on}."""
    h = hashlib.sha256()
    files = [gt.REPO / p for p in ("Cargo.lock", "companion/Cargo.toml", "tools/rig.sh", "tools/gametest/__init__.py", "tools/gametest/lagproxy.py")]
    for folder, kind in (("mod", "*"), ("companion/src", "*.rs")):
        files += [f for f in (gt.REPO / folder).rglob(kind) if f.is_file() and f != gt.REPO / DEV]
    for f in sorted(files):
        h.update(str(f.relative_to(gt.REPO)).encode() + b"\0" + f.read_bytes())
    game = gt.RIG / "home/.local/share/Steam/steamapps/common/Fields of Mistria/assets.bak.zip"
    h.update(str(game.stat().st_size if game.exists() else 0).encode())
    dev = dev_commands((gt.REPO / DEV).read_text())
    out = {}
    for n in names:
        own, words = scenario_uses(scenarios[n])
        k = h.copy()
        for f in sorted(own):
            k.update(f.name.encode() + b"\0" + f.read_bytes())
        for c in sorted(dev):
            if c == "" or c in words:
                k.update(c.encode() + b"\0" + dev[c].encode())
        out[n] = k.hexdigest()
    return out
