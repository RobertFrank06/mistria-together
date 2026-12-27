# Test review: tools/gametest (branch improve/smooth-multiplayer, 2026-12-27)

Read-only review; nothing was run. Scenario names are files in tools/gametest/scenarios.

## 0. Urgent: mine_arena_chest cannot pass as written

`expect(g.state().get("tick_errors", 0) == 0, ...)`: the state always sends
`tick_errors` as a struct (MtDev.gml:2268, `_rt[$ "tick_errors"] ?? {}`), and
`{} == 0` is False. Unless it skips (no enemy floor), it fails at that line.
Use `not g.state().get("tick_errors")`. (By reading; not run.)

## A. Scenarios that can pass with the feature broken (most serious first)

1. game_version_refused: `until(title or not online)` is already true when
   title_join is sent (the guest is at the title, offline). Then 4 s, then
   "is at the title". A join slower than 4 s, or any other join failure,
   passes with the version check removed. No notice text is checked, and the
   mod-list toast (README "shows a notice") is not checked.
2. night_return_after_it: after the loop `while cal(host) == c0` nothing checks
   that the host's night ended. If it never ends, both calendars stay c0 and
   `expect_equal(cal(guest), cal(host))` passes.
3. progress_museum_reward_offline: "the reward came once" is checked right after
   the second rejoin; `host.settle() if hasattr(host, "settle") else None` is a
   no-op (Game has no settle). A second reward that arrives a moment later passes.
4. quest_box_shared (working tree): "it closes" cannot fail (`chest_close`
   returns None, so `cmd(...) is None` is always true). "the host still has a
   box" passes when the farmhand's removal never reaches the host; no positive
   control (the host's log "quest box of ... put back", or the box seen gone).
5. factory_collect_farmhand: `seen_both or most[1] == 1 or most[0] == 1` passes
   when only one game ever sees the reward.
6. tesserae_shared, second half: `n[0] <= 10 and n[1] <= 10` passes when neither
   shake gives any coin.
7. rain_spell_local: no check that the host's cast made rain at all; a no-op
   spell passes. It also does not test MECHANICS "rain shared".
8. farm_held_while_cut_off: docstring and README say "a bed still works"; the
   scenario never uses a bed.
9. live_rugs: neither `put` is checked; if both placements fail the two farms
   are equal and it passes.
10. animals_care: raises Skip when the farmhand has no animal although the host
    was just asserted to have one. That is the regression it should fail on; the
    run still exits 0. Same pattern: secret_chest_personal ("no chest for the
    farmhand"). mine_arena_chest, mine_enemy_floor, monsters_two_at_once can
    also Skip and leave the suite green.
11. spike_lag asserts nothing; spike_big_farm only asserts the farm is big (no
    frame-time limit, although commit e454de5 cites it for 60 -> 20 ms).
12. mine_different_floors only asserts the two peers' `loc` differ (true with
    shared mines broken). mine_chest_hit never checks the hit changed anything.
13. live_place_refused: never checks the host refused the chest first; a broken
    guard that places it under the player passes.
14. farmhand_adopt_copy / farmhand_solo_refused: "refused" is a 5 s window; a
    slow accepted join passes (the first also has no positive signal of refusal).
15. monsters_shared docstring/MECHANICS: "drops go to the killer" is never checked.
16. shop_stock_same passes if every store list is empty.

## B. Not what the runner comments say

- spike_eight_players ("only runs by name", ~25 GB), spike_lag and
  spike_big_farm have no `MANUAL = True`, so `gametest.py run` (release
  checklist) includes them (`select` excludes only MANUAL). On 8 GB the
  eight-player one gets games killed.
- child_farmhand and fuzz_messages are MANUAL, yet MECHANICS counts
  child_farmhand as the OK proof for wedding/children.
- night_perk_farmhand docstring still says "Fails today".
- MtDev.gml has two `case "popup_close"` (650 and 1966); the second is dead.

## C. Flaky by design

- Wall-clock thresholds: hit_seen_fast (median < 250 ms), movement_smooth,
  movement_start_stop (<= 1 % frozen frames), join_no_host_freeze (250 ms),
  clock_day_length (48 +- 8 /s), clock_guest_menu / clock_host_menu /
  clock_host_pause (game seconds per real seconds), spike_eight_players (fps).
- Log-text waits (AGENTS says the log is late and rate limited):
  night_disconnect, menu_key_hint (counts == 1), ipc_write_failures,
  peer_faults, bug_report, peer_guards.
- Fixed sleeps standing in for "the message arrived": animals_care,
  animals_pet_same_moment, animals_rejoin_hearts, farm_expansion (8 s),
  proposal_ring (8 s), progress_heart_event_personal (10 s), mines_door_shared
  (8 s), building_sign_guest, mine_floor_late_arrival, breeding_farmhand (5 s),
  secret_caves_shared, wallet_stale_personal (1.5 s).
- Depends on the day's random content: mine_arena_chest, mine_enemy_floor,
  monsters_shared (needs a floor with 2 monsters), mine_treasure_room,
  lag_play_together (random loss).
- `_wallet.setup_golds` and `_night.wait_morning` return silently on timeout.
- Default `--retries 1` turns a half-the-time bug into "PASSED ON RETRY".

## D. Developer shortcuts instead of the real path

- progress_unlock / progress_unlock_by_guest: `wm_enable` calls the mod's own
  mt_progress_fulfill_mod; no unlock made by the game is followed.
- decor_guest_refused: only the guard; "loses nothing" not checked.
- quest_box_shared `take` erases the node instead of turning the box in.
- mine_rock_shared / mine_floor_late_arrival `mine_break` erases the node
  (no pickaxe, ladder score or drops).
- host_new_day `newday`; farmhand_no_early_save `guard_check` (sets adopted by
  hand); progress_mine_depth sets the variable; scene_hides_player /
  scene_clock_runs `scene_flag`; marry_* `propose`; sync_upper_floor sets DECOR.

## E. Claims with no scenario

README:
- First-join backup under mod_data/.../backups is never overwritten on
  reconnect (also AGENTS rule). Nothing tests it, nor the prune to 3 copies.
- Rank rewards go to each player's own renown chest; rank mode switched from
  F9 / Host settings (only `session_host rank` is used).
- Fishing bobber and thread drawn for others (dev `fake_bobber` exists, unused).
- A farmhand cannot sell animals (only the adopt menu is tried).
- Mines: monster drops go to the killer.
- Hosting through a relay from the game; settings smoothing_frames,
  send_interval, no_focus_pause.
- README says a townsperson is locked "while that player is online";
  marry_offline_player asserts (and MECHANICS says) it stays locked offline.
DESIGN:
- 4: at 2:00 a player in a menu or scene passes out when it closes.
- 4: "Paused by <host>" notice; 5: stamina/health penalties stay personal and
  that a passed-out player cannot get up (only the button lock is tested).
- 7: the host is told who is using a chest (only refusal is tested).
- 11: per-frame cost under 1 ms (no threshold anywhere).
MECHANICS:
- "rain shared" (see A7); cradle; bobber ("looked at"); Fire Breath against
  monsters.

## F. Fixes in main..HEAD (and the working tree) without a test

Working tree: Fantastic Finds in the floor look (`ff`, MtMines) has no test
(mine_same_floor_perks gives only Treasured and Void Sight); the replaced room
after a won fight being private (`mt_mines_arena_replaced`) and the arena chest
being protected from a removal (`mt_sync_apply_delete`) are untested
(mine_arena_chest: only a hit, only the host revisits); `first_since` reset.

- e454de5: pose rate for players elsewhere and on coming back together;
  frame-time fixes (A11); the join error texts / address list.
- 77514e5: shared-wallet changes counted per process (rejoin from the title);
  open chest icon / crafting switch follow a replaced chest.
- 0a3e40f: hub drops old poses (check companion tests); batch file held by a
  virus scanner read again.
- 7d5b837: an item on its way into the bag when its player leaves the room.
- 43672c0: a newcomer learns who is in bed; shared-wallet debt follows the
  farmhand (also in TODO); a refused object is sent after a snapshot.
- de48094: house stairs while cut off; a reloaded save starts with fresh mines.
- 90796ca: switching shared mines off and on keeps the day's floors; a trip
  begun before the switch stays private; bed while cut off.
- 584920c: quitting to the title shows no "connection lost".
- 34dcb1d: a snapshot that lost a part is asked for again.
- e6a42d7: hosting alone sends no poses.

## G. Ten missing scenarios

None of these has been run. Each is meant as tools/gametest/scenarios/<NAME>.py.
Run each against a build with the feature deliberately broken where noted, to
see it fail. Where a scenario covers behaviour never exercised before, a failure
may be the scenario's assumption; the doubtful points are listed under it.

### 1. farmhand_character_kept (README: the farmhand keeps their own character)

farmhand_rejoin only checks name and gold, and gold comes from the host's ledger.

```python
"""What is personal stays with the farmhand through a night, leaving and joining
again: the bag, a quest and the story seen. None of it reaches the host."""
from gametest import expect, expect_equal, join_farmhand, settle
from gametest.scenarios._night import cal, finish_night, go_home

NAME = "farmhand_character_kept"
TAGS = ("farmhand",)
PLAYERS = 2
MODES = ["new", "title"]
QUEST = "repair_the_bridge"
SCENE = "break_ruins_seal_pt_1"


def mine(g):
    return (g.cmd({"cmd": "inv_count", "item": "potato"})["count"],
            g.cmd({"cmd": "quest", "id": QUEST})["active"],
            g.cmd({"cmd": "scene_seen", "id": SCENE})["seen"])


def run(session):
    host, guest = session.host, session.guests[0]
    host.cmd({"cmd": "session_host"})
    host.wait(lambda s: s.get("online"), "host online", 40)
    join_farmhand(session, guest, "Mia")
    settle(guest, 30)
    guest.cmd({"cmd": "give", "item": "potato", "count": 7})
    guest.cmd({"cmd": "quest_start", "id": QUEST, "stage": 1})
    guest.cmd({"cmd": "scene_mark", "id": SCENE})
    had = mine(guest)
    expect_equal(had, (7, True, True), "the farmhand has its things")
    host_had = mine(host)
    expect_equal(host_had[0], 0, "the host got no potatoes")
    games = [host, guest]
    go_home(games)
    c0 = cal(host)
    for g in games:
        g.cmd({"cmd": "bed", "action": "sleep"})
    finish_night(games, c0)
    settle(guest, 60)
    expect_equal(mine(guest), had, "after the night")
    guest.cmd({"cmd": "save"})
    guest.cmd({"cmd": "quit_to_title"})
    guest.wait(lambda s: s.get("title"), "back at the title", 60)
    join_farmhand(session, guest, "")
    settle(guest, 30)
    expect_equal(mine(guest), had, "after joining again")
    expect_equal(mine(host)[0], 0, "and the host still has none")
```

Doubt: the host's quest and scene state are not asserted because a fresh host may
legitimately differ; only the bag is.

### 2. farmhand_saves_safe (AGENTS rule: first backup never overwritten; solo saves untouched)

```python
"""The player's own saves: joining from a game that has a solo farm leaves that
save as it was, and the backup made of the farmhand save is the first one for
good, however often the farmhand comes back."""
from gametest import expect, expect_equal, join_farmhand, settle, sha256, until

NAME = "farmhand_saves_safe"
TAGS = ("farmhand",)
PLAYERS = 2
MODES = ["new", "new"]      # the second game starts with a solo farm of its own


def run(session):
    host, guest = session.host, session.guests[0]
    solo = guest.cmd({"cmd": "save"})["path"]
    before = sha256(solo)
    guest.cmd({"cmd": "quit_to_title"})
    guest.wait(lambda s: s.get("title"), "back at the title", 60)
    host.cmd({"cmd": "session_host"})
    host.wait(lambda s: s.get("online"), "host online", 40)

    backups = guest.data / "mod_data" / "mistria_together" / "backups"

    def first():
        return [f for f in backups.glob("*.sav") if not f.name.startswith("adopted_")] if backups.exists() else []

    def rejoin(name, gold):
        join_farmhand(session, guest, name)
        settle(guest, 30)
        guest.cmd({"cmd": "gold", "set": gold})
        guest.cmd({"cmd": "save"})

    def leave():
        guest.cmd({"cmd": "quit_to_title"})
        guest.wait(lambda s: s.get("title"), "back at the title", 60)

    rejoin("Mia", 111)
    leave()
    rejoin("", 222)
    until(lambda: len(first()) == 1, "a backup of the farmhand save", 20)
    kept, digest = first()[0], sha256(first()[0])
    leave()
    rejoin("", 333)
    leave()
    expect_equal([f.name for f in first()], [kept.name], "still the one backup")
    expect_equal(sha256(kept), digest, "and it was not written over")
    expect_equal(sha256(solo), before, "the solo farm's save is as it was")
```

Doubts: `save` returning `path` is used by farmhand_solo_refused. mt_sync_backup_save
sets `backed_up` per session state; if that survives a quit to the title, no
backup appears at the second join, which would itself be a bug worth knowing.

### 3. harvest_farmhand (README: harvesting goes through the host; no scenario harvests)

```python
"""The farmhand grows turnips (Growth spell) and picks one: the crop is gone for
the host, one turnip comes of it for the two of them, and the host cannot pick
it a second time."""
import time

from gametest import expect, expect_equal, settle, teleport, until

NAME = "harvest_farmhand"
TAGS = ("sync", "items")
PLAYERS = 2
SETUP = "farm"


def turnips(games):
    bags = sum(g.cmd({"cmd": "inv_count"})["count"] for g in games)
    lying = sum(1 for i in games[0].cmd({"cmd": "items_near"})["items"] if i["item"] == "turnip")
    return bags + lying


def there(g, c):
    return g.cmd({"cmd": "object_at", "x": c[0], "y": c[1]})["object"]


def run(session):
    session.connect()
    host, guest = session.host, session.guests[0]
    teleport([guest, host], "farm", 800, 800)
    s = guest.state()
    tx, ty = ((int(s["x"]) // 16) * 16) // 8, ((int(s["y"]) // 16) * 16) // 8
    for x in range(tx - 2, tx + 4):
        for y in range(ty - 2, ty + 4):
            if there(guest, (x, y)):
                guest.cmd({"cmd": "erase", "x": x, "y": y})
    c = (tx + 2, ty)
    guest.cmd({"cmd": "till", "x": c[0], "y": c[1]})
    expect(guest.cmd({"cmd": "plant", "x": c[0], "y": c[1]})["planted"], "a turnip is planted")
    until(lambda: there(host, c), "the host to have it", 15)
    r = guest.cmd({"cmd": "spell", "name": "growth"})
    expect(r["cast"], f"Growth cast ({r})")
    until(lambda: guest.cmd({"cmd": "use", "x": c[0], "y": c[1]})["ready"], "the turnip to be ripe", 40, step=1)
    until(lambda: host.cmd({"cmd": "use", "x": c[0], "y": c[1]})["ready"], "ripe for the host too", 20, step=1)
    had = turnips([host, guest])
    expect(guest.cmd({"cmd": "use", "x": c[0], "y": c[1], "go": True})["used"], "the farmhand picks it")
    until(lambda: not there(host, c), "the crop to be gone for the host", 15)
    settle(guest, 30)
    until(lambda: turnips([host, guest]) > had, "the turnip to exist", 15)
    time.sleep(2)
    got = turnips([host, guest]) - had
    print(f"    turnips from one crop: {got}")
    expect_equal(got, 1, "one turnip for one crop, not one in each game")
    expect(not there(guest, c), "and it stays picked")
```

Doubts: a turnip crop yields one (`prototype.count`); adjust if not. `use` throws
once the crop is gone, so the host's second try is covered by `there`. Items in
items_near are read from the host only, so a turnip that exists only on the
farmhand's floor is not counted and fails the scenario, as it should.

### 4. holder_crash_frees_chest (README: one player at a time; nothing covers a holder that crashes)

```python
"""The farmhand's game dies with a chest open: the host gets the chest back."""
from gametest import expect, until

NAME = "holder_crash_frees_chest"
TAGS = ("items", "farmhand")
PLAYERS = 2
SETUP = "farm"


def items(g):
    return g.cmd({"cmd": "chest_state"})


def run(session):
    session.connect()
    host, guest = session.host, session.guests[0]
    at = host.cmd({"cmd": "place_free", "object": "basic_wood_chest_light"})
    x, y = at["x"], at["y"]
    until(lambda: guest.cmd({"cmd": "chest_count", "x": x, "y": y})["count"] == 0, "the farmhand to have the chest", 20)
    guest.cmd({"cmd": "chest_open", "x": x, "y": y})
    until(lambda: items(guest)["menu"], "the farmhand's menu", 15)
    until(lambda: items(host)["locks"], "the host to have the lock", 15)
    host.cmd({"cmd": "chest_open", "x": x, "y": y})
    expect(not items(host)["menu"], "the chest is the farmhand's for now")
    guest.kill()
    host.wait(lambda s: len(s.get("peers", [])) == 0, "the farmhand to be gone", 60)
    until(lambda: not items(host)["locks"], "the lock to be let go", 20)
    host.cmd({"cmd": "chest_open", "x": x, "y": y})
    until(lambda: items(host)["menu"], "the host opens its chest", 15)
```

### 5. ui_leave_and_stop (README: F9 panel Leave / Stop hosting; only Cancel is pressed today)

```python
"""The real buttons: the farmhand leaves from its panel and is at the title, the
host no longer counts it; the host stops hosting from its panel and plays on."""
from gametest import expect, until

NAME = "ui_leave_and_stop"
TAGS = ("menu", "farmhand")
PLAYERS = 2
SETUP = "farm"


def press(g, what):
    g.cmd({"cmd": "ui_open", "page": "panel"})
    until(lambda: g.cmd({"cmd": "ui_page"})["id"] == "panel", f"{g.name}'s panel", 10)
    g.cmd({"cmd": "ui_tap", "label": what})
    until(lambda: g.cmd({"cmd": "ui_page"})["id"] == "disconnect_confirm", "the question", 10)
    g.cmd({"cmd": "ui_tap", "label": what})


def run(session):
    session.connect()
    host, guest = session.host, session.guests[0]
    press(guest, "Leave")
    guest.wait(lambda s: s.get("title"), "the farmhand at the title", 60)
    host.wait(lambda s: len(s.get("peers", [])) == 0, "the host alone", 30)
    expect("lost" not in (guest.state().get("notice_last") or "").lower(),
           f"leaving is not a lost connection ({guest.state().get('notice_last')!r})")
    press(host, "Stop hosting")
    host.wait(lambda s: not s.get("online"), "the session stopped", 30)
    expect(host.state().get("in_world"), "the host stays on the farm")
```

Also covers commit 584920c (no "connection lost" on quitting to the title), as
far as `notice_last` carries that text.

### 6. night_two_am_in_menu (DESIGN 4: a player in a menu at 2:00 passes out when it closes)

```python
"""At 2:00 the farmhand has a menu open: the host passes out and waits, the
farmhand's day ends only once the menu is closed, and both reach the same day."""
import time

from gametest import expect, expect_equal
from gametest.scenarios._night import cal, finish_night, go_home

NAME = "night_two_am_in_menu"
TAGS = ("night", "clock")
PLAYERS = 2
SETUP = "farm"


def night(g):
    return g.state().get("night") or {}


def run(session):
    session.connect()
    host, guest = session.host, session.guests[0]
    go_home(session.all)
    c0 = cal(host)
    guest.cmd({"cmd": "menu_open"})
    host.cmd({"cmd": "clock", "set": 26 * 3600 - 60})
    host.wait(lambda s: (s.get("night") or {}).get("eod"), "the host's summary at 2:00", 90)
    time.sleep(8)   # nothing must happen on the farmhand's side
    expect(not night(guest).get("eod"), "no summary while the menu is open")
    expect_equal(cal(host), c0, "and the night waits for the farmhand")
    guest.cmd({"cmd": "menu_close"})
    guest.wait(lambda s: (s.get("night") or {}).get("eod"), "the farmhand passes out once the menu closes", 60)
    finish_night(session.all, c0)
    expect_equal(cal(guest), cal(host), "both in the same new day")
```

Doubt: `menu_open` only sets the pause flag; a real menu (`ui_open panel`) does
not pause in this mod's panel, so the flag is the closer stand-in.

### 7. quest_box_host_alone (working tree MtItems: the box comes back with nobody else there)

```python
"""The farmhand hands the box away and leaves; the host, now alone, still needs
it and gets it back."""
from gametest import expect_equal, teleport, until

NAME = "quest_box_host_alone"
TAGS = ("progress", "items")
PLAYERS = 2
SETUP = "farm"
QUEST = "repair_the_bridge"


def boxes(g, **kw):
    return g.cmd({"cmd": "quest_boxes", **kw})["boxes"]


def run(session):
    session.connect()
    host, guest = session.host, session.guests[0]
    host.cmd({"cmd": "quest_start", "id": QUEST, "stage": 1})
    box = boxes(host)[0]
    teleport([host], box["room"], box["x"] * 8 + 12, box["y"] * 8 + 28)
    guest.cmd({"cmd": "session_off"})
    host.wait(lambda s: len(s.get("peers", [])) == 0, "the host alone", 30)
    boxes(host, take=True)
    until(lambda: len(boxes(host)) == 1, "the box to be put back", 10)
    expect_equal(boxes(host)[0]["quest"], QUEST, "the box of that quest")
```

Fails without the working-tree change (the check ran only with company). The
`until` can succeed on its first poll only if `take` did nothing; `take` returns
the boxes it saw before erasing, so no separate "it was gone" read is reliable
within one second.

### 8. mine_same_floor_fantastic (working tree: `ff` in the floor look)

```python
"""The farmhand has Fantastic Finds, the host does not. A shared floor is still
the same for both, and the farmhand keeps its perk."""
from gametest import expect, expect_same_world
from gametest.scenarios._mines import enter

NAME = "mine_same_floor_fantastic"
TAGS = ("mines",)
PLAYERS = 2
SETUP = "farm"


def run(session):
    session.connect()
    host, guest = session.host, session.guests[0]
    guest.cmd({"cmd": "perk", "name": "fantastic_finds"})
    expect(guest.cmd({"cmd": "mine_look"})["ff"] == 1, "the farmhand has the perk")
    expect(host.cmd({"cmd": "mine_look"})["ff"] == 0, "the host does not")
    for floor in (4, 8, 13, 17, 26, 34, 47, 55, 68, 77, 86, 94):
        enter(session, [floor, floor])
        expect_same_world(session.all, "grid", timeout=10)
        expect(guest.cmd({"cmd": "mine_look"})["ff"] == 1, f"still the farmhand's after floor {floor}")
        expect(host.cmd({"cmd": "mine_look"})["ff"] == 0, f"and not the host's after floor {floor}")
```

Check it fails with the `ff` lines of mt_mines_look_hold removed; the perk may
touch few floors, so add floors if it still passes.

### 9. wallet_spend_then_title (commit 77514e5: a lost change is sent after rejoining from the title)

```python
"""Shared wallet: the line dies, the farmhand buys something and quits to the
title before anybody notices. Back again, the purchase still counts."""
import time

from gametest import RIG_PORT, expect, join_farmhand, settle
from gametest.lagproxy import LagProxy
from gametest.scenarios._wallet import gold, wait_gold

NAME = "wallet_spend_then_title"
TAGS = ("wallet", "farmhand")
PLAYERS = 2
MODES = ["new", "title"]


def run(session):
    host, guest = session.host, session.guests[0]
    host.cmd({"cmd": "session_host", "wallet": "shared"})
    host.wait(lambda s: s.get("online"), "host online", 40)
    with LagProxy(int(RIG_PORT), delay=0.02, jitter=0.0, loss=0) as net:
        addr = f"127.0.0.1:{net.port}"
        join_farmhand(session, guest, "Mia", addr)
        settle(guest, 30)
        host.cmd({"cmd": "gold", "set": 1000})
        expect(wait_gold(guest, 1000, timeout=20), f"the pool is shared ({gold(guest)})")
        time.sleep(1)
        net.silent = True
        time.sleep(1)
        guest.cmd({"cmd": "spend", "amount": 70})
        guest.cmd({"cmd": "quit_to_title"})
        guest.wait(lambda s: s.get("title"), "back at the title", 60)
        expect(gold(host) == 1000, f"the purchase has not reached the host ({gold(host)})")
        host.wait(lambda s: len(s.get("peers", [])) == 0, "the host gives the farmhand up", 90)
        net.silent = False
        join_farmhand(session, guest, "", addr)
        expect(wait_gold(host, 930, timeout=30), f"the purchase counts ({gold(host)})")
        expect(wait_gold(guest, 930), f"for the farmhand too ({gold(guest)})")
```

Doubts: `join_farmhand` with a LagProxy address is assumed to work as
`connect(addr=...)` does. A silent proxy that replays held bytes when it comes
back would deliver the old message by itself; the "not reached" check plus
waiting for the host to drop the peer guards that.

### 10. bobber_seen (MECHANICS: the cast bobber is "looked at, no scenario")

```python
"""A bobber in the water is seen by the other player, and goes when the line is
reeled in."""
from gametest import FARM_X, FARM_Y, expect, teleport, until

NAME = "bobber_seen"
TAGS = ("sync",)
PLAYERS = 2
SETUP = "farm"


def bob(g):
    p = g.state().get("peers") or []
    return ((p[0].get("ghost") or {}).get("bob") or "") if p else ""


def run(session):
    session.connect()
    host, guest = session.host, session.guests[0]
    teleport(session.all, "farm", FARM_X, FARM_Y)
    host.wait(lambda s: s.get("peers") and s["peers"][0].get("ghost"), "the farmhand drawn", 20)
    expect(bob(host) == "", "no bobber yet")
    guest.cmd({"cmd": "fake_bobber", "x": FARM_X + 40, "y": FARM_Y})
    until(lambda: bob(host) == "spr_tool_lure_old_cast", "the host to see the bobber", 10)
    guest.cmd({"cmd": "fake_bobber"})
    until(lambda: bob(host) == "", "the bobber to go", 10)
```

Limit: this checks the pose arriving, not the drawing; a draw error is only
logged (mt_bobber_draw). `fake_bobber` skips the read from obj_bobber.

## H. Small fixes to existing scenarios

- night_return_after_it: after the loop add `expect(cal(host) != c0, "the host's night ended")`.
- game_version_refused: wait on `notice_last` naming the version instead of `title or not online`.
- progress_museum_reward_offline: replace the no-op `host.settle()` line with a fixed "nothing must happen" window.
- quest_box_shared: `guest.cmd({"cmd": "chest_close"}); until(lambda: not items(guest)["menu"], ...)`.
- factory_collect_farmhand: require one reward seen by both.
- tesserae_shared: require the sum of the two shakes to be exactly one tree's coins.
- rain_spell_local: assert `weather_now` shows a spell on the caster.
- gametest.py: list "passed on retry" in the final summary; fail a scenario whose games report any `tick_errors`; mark spike_lag, spike_big_farm, spike_eight_players MANUAL.
## What was checked

Read: AGENTS.md, TODO.md, docs/MECHANICS.md, README.md, DESIGN.md,
tools/gametest.py, tools/gametest/__init__.py, every non-spike scenario (from a
dump with comments and imports stripped), spike_lag / spike_big_farm /
spike_eight_players / spike_playtest, the relevant parts of MtDev.gml and a few
mod functions, `git log main..HEAD` and the uncommitted diff, the names in
companion/tests (their bodies were not reviewed).

Not done: no rig, scenario, game or cargo run; the scenarios above are not even
syntax-checked by running them. The other spike_*.py files were not read. Claims
of "no scenario" rest on reading and keyword search and may miss an indirect
assertion. Items in F marked "check companion tests" were not checked there.
