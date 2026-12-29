"""What lies on the ground near a player."""


def near(g):
    return g.cmd({"cmd": "items_near"})["items"]


def kinds(g):
    return sorted(i["item"] for i in g.cmd({"cmd": "items_near"})["items"])
