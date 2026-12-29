"""The open page of the multiplayer menus."""
from gametest import until


def page(g):
    return g.cmd({"cmd": "ui_page"})


def wait_page(g, pid, timeout=8):
    until(lambda: page(g)["id"] == pid, f"page {pid}", timeout)
    return page(g)
