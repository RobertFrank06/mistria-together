"""V16: applying somebody else's change must not swallow a change this player
made nearby (or on the same soil block) that the scan has not reported yet."""
from gametest import expect, until
from gametest.scenarios._live import objects, present

NAME = "live_change_next_to_remote"
TAGS = ("sync",)
PLAYERS = 2
SETUP = "farm"


def take_pair(free):
    """Two objects, the first inside the block that applying a change to the
    second looks at again."""
    for local in free:
        for remote in free:
            if local != remote and all(0 <= local[i] - remote[i] <= 6 for i in (0, 1)):
                free.remove(local)
                free.remove(remote)
                return local, remote
    expect(False, f"two objects close enough among {free}")


def run(session):
    session.connect()
    host, guest = session.host, session.guests[0]
    free = objects(host)
    expect(len(free) >= 6, f"enough objects near the start ({len(free)})")
    for me, other, who in ((guest, host, "guest"), (host, guest, "host")):
        # Next to another object that somebody else removes.
        (x, y), (rx, ry) = take_pair(free)
        me.cmd({"cmd": "erase_then_remote", "x": x, "y": y, "remote": "wd", "rx": rx, "ry": ry})
        until(lambda: not present(other, x, y), f"the {who}'s removal next to a remote one arrives", 10)
        expect(True, f"the {who}'s removal next to a remote one arrives")
        # On the soil block somebody else's soil change names.
        x, y = free.pop(0)
        me.cmd({"cmd": "erase_then_remote", "x": x, "y": y, "remote": "wt"})
        until(lambda: not present(other, x, y), f"the {who}'s removal on a changed soil block arrives", 10)
        expect(True, f"the {who}'s removal on a changed soil block arrives")
