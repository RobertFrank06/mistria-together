"""A whole day over a poor connection: the guest reaches the host only through a
relay that delays everything and hands it on in small pieces, and carries no
UDP (movement falls back to TCP). The session must hold, changes must arrive
both ways, and the night must bring a fresh world."""
import queue
import socket
import threading
import time

from gametest import RIG_PORT, expect, expect_same_world, teleport, until
from gametest.scenarios._night import cal, finish_night, go_home

NAME = "bad_network"
TAGS = ("sync",)
PLAYERS = 2
SETUP = "farm"

DELAY = 0.15          # seconds, each direction
PIECE = 700           # bytes per write: frames arrive in several parts
PACE = 0.004          # seconds between pieces (about 170 KB/s)


def _pump(source, sink):
    """Copy one direction, late and in pieces, keeping the order."""
    pending = queue.Queue()

    def read():
        try:
            while data := source.recv(65536):
                pending.put((time.monotonic() + DELAY, data))
        except OSError:
            pass
        pending.put((0, b""))

    def write():
        try:
            while True:
                due, data = pending.get()
                if not data:
                    break
                time.sleep(max(0, due - time.monotonic()))
                for start in range(0, len(data), PIECE):
                    sink.sendall(data[start:start + PIECE])
                    time.sleep(PACE)
        except OSError:
            pass
        for s in (source, sink):
            try:
                s.shutdown(socket.SHUT_RDWR)
            except OSError:
                pass

    threading.Thread(target=read, daemon=True).start()
    threading.Thread(target=write, daemon=True).start()


def _relay(listener, opened):
    while True:
        try:
            near, _ = listener.accept()
            far = socket.create_connection(("127.0.0.1", int(RIG_PORT)))
        except OSError:
            return
        opened.extend((near, far))
        _pump(near, far)
        _pump(far, near)


def run(session):
    host, guest = session.host, session.guests[0]
    listener = socket.create_server(("127.0.0.1", 0))
    opened = []
    threading.Thread(target=_relay, args=(listener, opened), daemon=True).start()
    try:
        session.connect(f"127.0.0.1:{listener.getsockname()[1]}", timeout=90)
        expect(opened, "the guest goes through the slow relay")

        objs = host.cmd({"cmd": "find"})["objects"]
        a, b = objs[0], objs[1]
        host.cmd({"cmd": "erase", "x": a["x"], "y": a["y"]})
        host.cmd({"cmd": "till", "x": 810 // 8, "y": 810 // 8})
        guest.cmd({"cmd": "erase", "x": b["x"], "y": b["y"]})
        guest.cmd({"cmd": "till", "x": 830 // 8, "y": 830 // 8})
        expect_same_world(session.all, "near", timeout=15)

        go_home(session.all)
        before = cal(host)
        for g in session.all:
            g.cmd({"cmd": "bed", "action": "sleep"})
        finish_night(session.all, before)
        until(lambda: cal(guest) == cal(host), "both in the new day", 30)
        teleport(session.all, "farm", 800, 800)
        expect_same_world(session.all, "near", timeout=60)
        expect(guest.state().get("online"), "the guest is still online")
        time.sleep(2)   # the log is the game's redirected output and can lag (X53)
        expect("session ended" not in guest.log(), "the connection never dropped")
    finally:
        listener.close()
        for s in opened:
            s.close()
