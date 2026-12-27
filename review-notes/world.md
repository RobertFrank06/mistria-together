# World sync review (MtSync.gml, several players on one farm)

Branch improve/smooth-multiplayer (with the uncommitted edits), 2026-12-27.
All findings are from reading the code and the game scripts; nothing was run.
Game paths are under `assets/gml/scripts/GameplaySystems/Data/Grid/`.

## 1. A tree and the grass on its corner have the same identity (likely, data loss)

Mod: `MtSync.gml` identity is the root cell only: `mt_sync_find_by_root` (first
match, row by row), `live` / `sigs` keys in `mt_sync_scan_cell`, `_seen` in
`mt_sync_scan_signatures`, `mt_sync_object_key` (stale check, resend),
`mt_sync_retry_*`. The `wd` message carries no object id.
Game: `Trees.gml` `write_tree_to_location`: the footprint is 6x6 with the four
2x2 corners left free, so the root cell (0,0) of a tree is free. `Grass.gml`
`write_grass_to_location` writes 1x1 grass (`fiddle/object_prototypes/grass.toml`
`size = [1, 1]`) into any free grass cell, snapped to nothing. Grass grows back
on the farm, so some trees have grass whose root is the tree's root.
`mt_sync_job_object` already keys by kind for this reason; the live sync does not.

Steps and effects (grass G at x,y under tree T rooted at x,y):
- One player fells T. The sender publishes `wd x,y`. Every receiver's
  `find_by_root` finds G first (cell x,y comes before T's first cell x+2,y):
  G is erased, T stays. The stump `wo` (root x+2,y+2) is then refused (T is in
  the way). The receiver can fell T again: wood twice; if the feller was a
  farmhand, the host's save keeps the tree.
- One player chops T (not felled). The signature scan sees G first and skips T
  (`_seen["x:y"]`): the hits are never sent.
- One player cuts G. `live["x:y"]` is removed although T still stands; felling
  T afterwards publishes nothing (`_s.live[$ _old_key] != undefined` fails).
- A newer change to G replaces T's in `_s.last` (stale check and resend).

Minimal fix: put the object id in the identity: keys `x:y:object_id` for
`live`, `sigs`, `_seen`, `far_sigs`, `last`, `retry`; add `k` (object id name)
to `wd`, and pass it (from `wd.k` / `wo.o.object_id`) to
`mt_sync_find_by_root`, which skips other ids. A tree only changes id by being
replaced, which is already a removal plus a new object. Bump `MT_PROTO`.

Scenario (`tree_corner_grass`, sync): host `put` a tree at x,y on cleared grass,
then `put` grass at x,y; wait for the guest. (a) guest erases the tree through
cell x+2,y; expect on the host: no tree, grass still there. (b) again, `hit` the
tree; expect the same hit points on both. (c) erase the grass first, then the
tree. Confidence: high (code); how often a real farm has it: medium.

## 2. Applying a table change rewrites the message; a chest on a table then breaks for the third player and after a snapshot (3+ players, or a resend)

Mod: `mt_sync_host_receive` queues `_msg` for the other peers (`mt_send` keeps
the struct by reference; it is stringified at the end of the tick), stores the
same struct in `_s.last`, then `mt_sync_apply_change` -> `mt_sync_apply_object`
-> `_grid.load_objects([_obj], ...)`. Guest and host retry lists keep `_d` too.
Game: `__GridGeneral/Grid.gml` `load_objects` calls
`node.child_grid.load(obj.sub_grid_blob)`, and `load` overwrites
`data.inventories[i]` with a live `Inventory` struct (lines 1001-1008).
`InventorySlot` has method variables and a back reference to its inventory.

Steps: three players; a chest stands on a table in the house; guest A puts an
item in it. The host applies the change before the outbox is written, so the
message to guest B holds `Inventory` structs instead of arrays. Depending on
what `json_stringify` does with them, the message is dropped
(`mt_ipc_writable`), or B's `child_grid.load` throws at `array_length` after B's
table was already replaced (table left empty). In the second case B's signature
scan reports the empty table as B's own change, and the host applies it: the
chest and its contents are gone for everybody (when B stands within 12 cells).
The same struct is used again by `mt_sync_resend` (after any guest's `wa`), the
stale reply (`mt_send(_peer.id, _last.msg)`) and the retry list, so two
players can reach it too. `json_stringify` on a cyclic struct may also be a
hard crash: not checked.

Minimal fix: in `mt_sync_apply_object` (and nowhere else needed) give the game a
copy: `var _copy = json_parse(json_stringify(_obj));` before
`load_objects([_copy], ...)`, also in the rug branch.

Scenario (`table_chest_three`, extends `table_chest_watched`, PLAYERS = 3):
guest 1 puts into the chest on the table; expect all three to hold the same
count and the chest to stand on all three; then guest 2 `resync`s and the count
is still right. With 2 players: host `hold_apply` guest, guest puts, release:
the resent change must apply. Confidence: high that the struct is mutated and
reused; medium-high on the visible effect (depends on `json_stringify`).

## 3. A chest or machine on a table: phantom copies after every snapshot, and crafting from it is not sent (high, duplication)

Mod: `mt_sync_forget_replaced` and `mt_sync_scan_storage` /
`mt_sync_prime_storage` ask `mt_sync_node_in_grid(room_grid, node)`.
Game: a chest on a table is written into the table's `child_grid`
(`Furniture.gml` `write_furniture_to_location`, recursion near the top) with
coordinates relative to the table, and pushed to `STORAGE_NODES` with
`use_in_crafting` (line 869). Its parent in the room grid is never itself, so
the test is always false for it. `Recipe.gml` `maximum_fulfillment_for_component`
and `pay_component_costs` walk `STORAGE_NODES` in order.

Steps A: a chest with ingredients stands on a table in the house; a farmhand
joins (or a new morning loads a snapshot). The old table's chest stays in
`STORAGE_NODES` with its old contents, one more per snapshot. Crafting counts
it too and pays from it first (it is older in the list): the real chest keeps
the ingredients, the crafted item is real.
Steps B: the farmhand (or host) crafts from that chest while not within 12
cells of the table (farm, another room). The storage scan never matches a
child node, so nothing is sent: the other games keep the ingredients, and the
next snapshot gives them back.

Minimal fix: one helper that climbs to the room object
(`while (node.parent_grid != undefined && node.parent_grid.parent_node != undefined) node = node.parent_grid.parent_node;`)
used by `mt_sync_forget_replaced`, `mt_sync_scan_storage`,
`mt_sync_prime_storage` and `mt_sync_node_live` (check the table's signature
for a child chest).

Scenario (extend `storage_not_stale`): host puts a table and a chest on it,
then the guest `resync`s twice; `storage_stale` must stay 0 (the dev command
uses `mt_sync_node_live`, so make it climb too, or count list length before and
after). Second: `craft_from_chest` with the chest on a table and the guest on
the farm: the host's chest must go down. Confidence: high.

## 4. A change to a table replaces a chest on it that another player has open (medium)

Same root cause as 3, in `mt_sync_apply_object`: `mt_items_open_inventory`
compares `_it.held_node` with the table node, so `_open_inv` is undefined and
`mt_items_reattach` does not run; `mt_sync_drain_storage` then empties the
inventory the open menu works on (it recurses into `child_grid`).
`mt_items_check_release` also fails `mt_sync_node_in_grid` for the child, so no
final state is pushed.

Steps: A opens the chest on a table; B puts something else on the same table,
takes it off, or crafts from that chest (no lock). A's open menu goes empty;
what A then puts in goes into a chest that no longer exists.

Minimal fix: in `mt_sync_apply_object`, when `held_node`'s room object (helper
from 3) is the node being replaced, keep its inventory and give it to the new
child at the same child cell (as `mt_items_reattach` does).

Scenario (`table_chest_open_change`): farmhand `chest_open {on_table}`; host
`table_chest put 3`; expect `chest_in_room` `live` true (with the helper), then
close: both chests hold 3. Confidence: medium-high (read, not run).

## 5. An update of a piece of furniture erases it for the player standing against it (medium; needs a rig check)

Mod: `mt_sync_apply_object` erases the existing object, then `load_objects`.
Game: `write_furniture_to_location` -> `furniture_test_flag_mask` refuses when
`collision_rectangle(xx*8, yy*8, (xx+w)*8, (yy+h)*8, [obj_ari,
obj_player_animal, obj_pet, par_NPC])` hits (current grid only; rugs exempt).
The rectangle includes the footprint's far edges, and footprints with walkable
cells let a player stand inside. `obj_ari`'s mask is an 8x5 box
(`spr_character_mask`), and movement stops it at the cell edge, not before it.
X56 covered placing a new object; a replacement has the same refusal although
the object was already there.

Steps: A stands flush against (or on a walkable cell of) a chest, machine or
table; B changes it (puts an item in, crafts from it, feeds it). On A it
vanishes until A steps away. If A is the host, its own world lacks the object
and its contents meanwhile, and `mt_sync_retry_tick` drops the entry if
anything else takes that root. If A has that chest open (B crafting from it,
the `craft_from_chest` case), `mt_items_reattach` finds no node: what A moves
in the menu is lost or doubled.

Minimal fix: when `_existing` is replaced by the same `object_id`, keep the
blockers out of the check for that one load (move `obj_ari`,
`obj_player_animal`, `obj_pet`, `par_NPC` instances far off with `with`, load,
move them back).

Scenario (`chest_update_beside`): host `pos` at the chest's right edge (x =
(cx+w)*8 + 4, y in the middle of the chest) and then below it (y = (cy+h)*8 +
2); farmhand `twin_add`; expect `object_at` on the host to stay the chest.
`live_place_refused` uses a free spot, `chest_update_no_drop` and
`craft_from_chest` do not set positions. Confidence: high for walkable
footprints, medium for merely standing beside.

## 6. A building removed while a snapshot is being built crashes the joiner (low, narrow window)

Mod: `mt_sync_job_step` restarts the job when `DYNAMIC_GRIDS.count()` changes,
but a removal only sets an entry to undefined (`GridUtils.gml:361`), so the
count stays. Locations (the farm with the building) are serialized first,
interiors later; the removed one is written as `0`.
Game: `Grid.gml` `load_objects`, Building `dyn_index`:
`crash("no dynamic_index found matching stable index")` when the grid is
missing (and `write_building_to_location` reads it for a greenhouse).
Steps: a farmhand joins (the job takes several frames) and the host removes a
building in those frames, after the farm was written.
Minimal fix: compare the number of non-undefined interiors (or their ids) in
`mt_sync_job_step`. Scenario: dev hook that holds the job after the farm,
`building_remove`, release; the guest must end up adopted. Confidence: high
that the file is inconsistent; the window is under a second.

## 7. The deferred / retry list can drop changes (low)

`mt_sync_defer`, `mt_sync_retry_note`, `mt_sync_retry_forget` key entries by
`g:x:y` without the `r` flag that `mt_sync_object_key` has, and `defer` keeps
64 entries and silently drops the rest (`mt_sync_apply_terrain` is not
deferred, so only objects are lost). In a room with a twin (two barns or
greenhouses of one size, the player standing in the other), a path and an object
on the same root cell replace each other, and the 65th change of a session of
decorating is lost until the next morning. The same list holds what arrives for
the current room between a snapshot apply and the room swap (`_grid != GRID`
with the same location id). Fix: prefix the key with `r`; raise the cap (1024).
Scenario: `coop_twin_chest` with 70 `put`s and one rug plus chest on one cell in
the other coop, then leave and compare. Confidence: high (code), rarely met.

## Making snapshot loading shorter

Nothing here was timed; only TODO.md's numbers (330-490 ms, a third the farm).
Measure first: `try_read_json_file` of the world runs before `_started` in
`mt_sync_try_apply_pending`, so the logged time leaves out parsing, and after
it `mt_sync_prime_storage` serializes every chest again (`far_sigs` was reset).

1. Keep a room's old grid when both sides are empty: incoming `object_list` and
   `inventories` empty and the current grid has no object and no rug. A fresh
   `initialize_grid` + `load` of nothing gives the same content, because
   non-farm terrain is not in the save (`create_grid_serialization_data` writes
   a terrain buffer only for the farm). Conditions: not Farm, not PlayerHome
   (`apply_house_upgrade`), not PriestessQuarters (`setup_priestess_quarters`),
   not an `npc_farm` (`load_npc_farms`); keep that room's entries in
   `FORAGEABLES.candidate_positions` and `ARCHAEOLOGY.dig_sites_per_room`
   (only `initialize_grid` fills them, so do not reset them); empty its
   `lost_items` as a fresh grid would have; kept interiors must have the same
   `location_id` and `dyn_index`. If `GRID` itself was kept, the taxi (room
   rebuild) can be skipped too. The emptiness test is a GML loop over
   `node_len`: worth it only if measured cheaper than `initialize_grid`.
   A "same as the last snapshot" test is not enough: the guest's own overnight
   `new_day` and live changes alter its grids.
2. Spread `mt_sync_prime_storage` after an apply over the frames of the room
   swap (a few chests a frame): it only records known state, and the player
   cannot act during the swap.
3. Slicing the apply itself is not safe as the code stands. Live changes are
   not the problem (everything after `ws` is resent on `wa`); game globals are:
   `write_furniture_to_location` pushes to `STORAGE_NODES` / `FACTORIES` (old
   and new chests both count in crafting until `mt_sync_forget_replaced`),
   interiors must be in `DYNAMIC_GRIDS` before the farm loads (`load_objects`
   crashes on a missing `dyn_index`), and the auto feeder and statue read
   `DYNAMIC_GRIDS` while loading. It would need the player and menus locked for
   the whole load, i.e. a loading screen, not a shorter load.
4. Unchecked side note: `new Grid` creates nine `ds_map`s and every snapshot
   makes a grid per location without destroying the old maps. If this runtime
   does not collect them, memory grows each morning.

## Checked and found sound

- Change numbers: `b` / `n` / `seen`, own changes never stale (`last.by`),
  soil checked per cell, `seen` set back to `ws` on apply with the newer changes
  resent; `_s.last` cleared at the host's new day.
- `mt_sync_order_in_world` holds `ws` below changes still waiting in the retry
  list; resend order by `n`; a crop arriving before its soil is retried.
- Retry: a refused new object is not forced over something placed there since;
  `wd` forgets the pending `wo` (but see 7); guest list cleared by a snapshot.
- Night: changes dropped while the gate is open; a guest does not scan between
  its own new day and the morning snapshot.
- Buildings: guest removals never sent or applied by the host; interior indexes
  are not reused after a removal (`reserve_dynamic_room` pushes); greenhouse
  watering travels with the building in the farm part and is applied after the
  interiors exist; snapshot load order matches `LoadGame.gml` (interiors first).
- Storage draining before erase (tables included) and the replaced-grid cleanup
  for chests and machines standing directly in a room (not on tables, see 3).
- Rugs as their own layer, including objects on rugs (rug load ignores the
  player check).
- Snapshot job: restart on a new day or a new building; dropped when the peer
  left; `wreq` de-duplication and the morning `send_all` with many joiners.

## Line index (tree at b9ef29e)

| # | Mod | Game (`Data/Grid/`) |
| --- | --- | --- |
| 1 | `MtSync.gml:1154` (find by root), `:1242` (scan cell), `:1303` (signatures), `:1792` (object key) | `Trees.gml:60-90`, `Grass.gml:18` |
| 2 | `MtSync.gml:1609` (also `:1584`), `:1898` (queued before apply), `:1821` (resend) | `__GridGeneral/Grid.gml:1008`, `:1110` |
| 3 | `MtSync.gml:491`, `:510`, `:1359`, `:1385` | `Furniture.gml:730`, `:870` |
| 4 | `MtSync.gml:1599`, `MtItems.gml:567`, `:589`, `:598` | same as 3 |
| 5 | `MtSync.gml:1572-1609`, `:1656` | `Furniture.gml:1987-2002` |
| 6 | `MtSync.gml:260` | `__GridGeneral/Grid.gml:1239`, `GridUtils.gml:361` |
| 7 | `MtSync.gml:1531`, `:1538`, `:1656`, `:1668` | |
