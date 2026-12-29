"""What stands and lies around a player, as each game has it."""


def lines(game):
    return game.cmd({"cmd": "digest", "scope": "near", "radius": 14})["lines"]


def objects(game):
    """(x, y) of the objects near the player."""
    out = []
    for line in lines(game):
        head = line.split("#")[0]
        if not head.startswith("soil@"):
            x, y = head.split("@")[1].split(",")
            out.append((int(x), int(y)))
    return out


def present(game, x, y):
    return any(l.split("#")[0].endswith(f"@{x},{y}") for l in lines(game))


def sync(game):
    return game.state().get("sync") or {}
