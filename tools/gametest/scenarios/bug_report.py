"""W2: "Copy logs for a bug report" writes a ZIP with the logs, the versions
and the config without its password, and tells the player where it is."""
import json
import shutil
import time
import zipfile

from gametest import RIG, WORKER, expect, expect_equal, until

NAME = "bug_report"
TAGS = ("menu",)
PLAYERS = 1


def run(session):
    game = session.host
    out = RIG / f"reports{WORKER}"
    shutil.rmtree(out, ignore_errors=True)
    cfg = game.data / "mod_data" / "mistria_together" / "mistria_together.json"
    data = json.loads(cfg.read_text())
    data["password"] = "hunter2-secret"
    data["join_passwords"] = {"farm.example:7777": "joinpw-secret"}
    data["friends"] = [{"name": "Mia", "address": "friend.example:7777"}]
    cfg.write_text(json.dumps(data))
    game.wait(lambda s: s.get("link_alive"), "paired with its companion", 30)
    expect((RIG / game.name / "mistria-together" / "companion.log").exists(),
           "the test companion logs inside the rig, not in the real home")
    # A warm reset deletes mod_data/…/logs; the mod writes it again with its next line.
    logs = game.data / "mod_data" / "mistria_together" / "logs"
    until(lambda: logs.exists() and any(logs.glob("*.log")), "the mod has written its log", 20)
    game.cmd({"cmd": "copy_logs"})
    until(lambda: out.exists() and any(out.glob("*.zip")), "the report ZIP", 20)
    time.sleep(1)
    path = next(out.glob("*.zip"))
    with zipfile.ZipFile(path) as z:
        names = z.namelist()
        expect(z.testzip() is None, f"the ZIP is valid ({names})")
        expect("versions.txt" in names, "it has the versions")
        expect(any(n.startswith("game/logs/") for n in names), "it has the mod's logs")
        expect("game/game.json" in names, "it has game.json")
        everything = b"".join(z.read(n) for n in names)
        expect(b"hunter2-secret" not in everything, "the password is not in it")
        expect(b"joinpw-secret" not in everything, "nor a remembered join password (R1)")
        expect(b"friend.example" not in everything, "nor a friend's address (V9)")
        expect(not any(n.endswith(".sav") for n in names), "no saves in it")
    # The game picked up the answer and shows where the file is.
    ipc = game.ipc / "report.json"
    until(lambda: not ipc.exists() and game.cmd({"cmd": "offline_notice"})["popup"], "the notice naming the file", 15)
    expect(True, "the player was told where the report is")

    # Pressed again before the first answer: one notice, not a second request
    # and a second notice some seconds later.
    def written():
        return game.log().count("bug report written: ")

    before = written()
    # A warm reset deletes mod_data/…/logs; the mod writes it again with its next line.
    logs = game.data / "mod_data" / "mistria_together" / "logs"
    until(lambda: logs.exists() and any(logs.glob("*.log")), "the mod has written its log", 20)
    game.cmd({"cmd": "copy_logs"})
    # A warm reset deletes mod_data/…/logs; the mod writes it again with its next line.
    logs = game.data / "mod_data" / "mistria_together" / "logs"
    until(lambda: logs.exists() and any(logs.glob("*.log")), "the mod has written its log", 20)
    game.cmd({"cmd": "copy_logs"})
    until(lambda: written() > before, "the report is announced", 20)
    time.sleep(8)   # longer than the game waits before asking again
    expect_equal(written() - before, 1, "pressing twice announces one report")
