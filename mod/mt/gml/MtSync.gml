// Mistria Together - MtSync.gml: one shared farm.
// SPDX-License-Identifier: GPL-3.0-or-later
//
// The host's save is the world. Sharing it has two parts:
//
//   Snapshots. When a guest joins, and again every morning, the host
//   serializes its grids with the game's own save code and ships them through
//   the companion as a compressed file. The guest loads them with the game's
//   own load code. Anything this file does not understand is still carried,
//   because it is the save format itself.
//
//   Live changes. Between snapshots every player watches the grid they are
//   standing in and reports what changed: objects placed, removed or altered,
//   soil tilled, soil watered. Watching is done by comparing the grid with a
//   private copy, a slice at a time, so it costs microseconds per frame and
//   needs no hooks into the hundreds of things that can touch a tile. The area
//   around the player is compared several times a second (that is where a
//   player's own actions land); the rest of the grid is swept every few
//   seconds to catch far-reaching effects such as spells.
//
// Changes are applied with the same grid calls the game uses, to whichever
// grid they belong to, so they are waiting for you when you walk back in.
//
// Every change goes through the host (DESIGN.md section 2). The host numbers
// what it passes on and remembers the last change to each object and soil
// block. A guest says with each change the last number it had seen (`b`): if
// someone else changed the same thing since then, the guest's change is
// dropped and the host's version is sent back to it.

#macro MT_SYNC_NEAR_RADIUS 12
#macro MT_SYNC_REACH_RADIUS 3
// X28: a farmhand may not use objects until the host's world is in, for at most this many frames.
#macro MT_SYNC_HOLD_FRAMES 1800
#macro MT_SYNC_NEAR_INTERVAL 4
#macro MT_SYNC_SIG_INTERVAL 10
#macro MT_SYNC_SWEEP_CELLS 600
#macro MT_SYNC_TERRAIN_BATCH 120
// Time a frame may spend on building a snapshot (the farm itself takes longer).
#macro MT_SYNC_JOB_BUDGET_US 5000

function mt_sync_state() {
    var _rt = __mt_rt();
    if (_rt[$ "sync"] == undefined) { mt_sync_reset(); }
    return _rt.sync;
}

function mt_sync_reset() {
    var _rt = __mt_rt();
    if (_rt[$ "sync"] != undefined) { mt_sync_stage_drop(); }
    _rt.sync = {
        // snapshots
        snap_seq: 0,
        want_snapshot: false,       // guest: waiting for the host's world
        requested_frame: -100000,
        pending: {},                // guest: snapshot parts received so far
        adopted: false,             // guest: running on the host's world
        backed_up: false,
        send_to: [],                // host: peers waiting for a snapshot
        send_all: false,
        job: undefined,             // host: the snapshot being built
        applied: 0,
        // live change detection (for the grid we are standing in)
        grid: undefined,
        oid: undefined,
        rx: undefined,
        ry: undefined,
        gk: undefined,
        wet: undefined,
        live: {},                   // "x:y" of an object's top-left -> object id
        sigs: {},
        sig_frame: {},
        cursor: 0,
        stor_cursor: 0,
        terrain_out: [],
        // the host's order of live changes
        order: 0,                   // host: number of the last change passed on
        seen: 0,                    // guest: highest number received
        last: {},                   // host: key -> { n, by, msg } of the last change
        // statistics for the dev overlay / tests
        sent: 0,
        received: 0,
        scan_us: 0,
    };
}

// A location id as text for logs and notices ("farm", "player_home", ...).
function mt_sync_location_name(_loc) {
    try { return string(location_id_to_string(_loc)); } catch (_e) { return "location " + string(_loc); }
}

// ---------------------------------------------------------------------------
// Session events
// ---------------------------------------------------------------------------

function mt_sync_on_online() {
    var _s = mt_sync_state();
    _s.last_snap = 0;   // a new session numbers its snapshots from 1 again
    if (mt_is_guest()) {
        _s.online_frame = __mt_rt().frame;
        _s.want_snapshot = true;
    }
}

// X28: true while a farmhand is still in the world it had before the host's
// first snapshot is in. Using an object (a harvest, a chest) now would give
// loot the snapshot then undoes. Bounded, so a lost snapshot cannot lock the
// player: after MT_SYNC_HOLD_FRAMES, or once loading failed for good, it lets go.
function mt_sync_holds_player() {
    var _rt = __mt_rt();
    if (!mt_is_guest()) { return false; }
    var _s = mt_sync_state();
    if (_s.adopted || (_s[$ "gave_up"] ?? false)) { return false; }
    if (_rt.frame - (_s[$ "online_frame"] ?? _rt.frame) > MT_SYNC_HOLD_FRAMES) { return false; }
    if (_rt.frame - (_s[$ "hold_toast"] ?? -100000) > 180) {
        _s.hold_toast = _rt.frame;
        mt_ui_toast("Waiting for the host's farm...");
    }
    _s.held_count = (_s[$ "held_count"] ?? 0) + 1;
    return true;
}

// True while a farmhand whose session dropped still stands on the host's farm.
// What it takes from there comes back with the next snapshot, and what it puts
// there is lost: a farmhand is only played while joined (DESIGN section 2).
function mt_sync_cut_off(_say = true) {
    var _rt = __mt_rt();
    if ((_rt.online && !mt_net_silent()) || !mt_farm_is_farmhand() || !mt_farm_state().was_joined || !mt_in_world()) { return false; }
    // The mines are its own then.
    if (GRID == undefined || GRID.location_id == LocationId.Dungeon) { return false; }
    var _s = mt_sync_state();
    if (_say && _rt.frame - (_s[$ "cut_toast"] ?? -100000) > 180) {
        _s.cut_toast = _rt.frame;
        mt_ui_toast("Not connected: the farm is out of reach until you are back");
    }
    return true;
}

// tool.targets filter: a tool swing (axe, hoe, pick) of a held farmhand hits
// nothing, like an object it may not use yet (X28).
function mt_sync_filter_tool_targets(_targets, _ctx) {
    try {
        if (mt_sync_holds_player() || mt_sync_cut_off()) { return EmptyList(); }
    } catch (_e) {
        mmapi_warn_rate_limited("mt_tool_targets", MT_MOD, "tool hold failed: " + string(_e));
    }
    return undefined;
}

// The host's calendar moved on (it slept): a fresh snapshot follows.
function mt_sync_on_host_day(_cal) {
    var _s = mt_sync_state();
    if (!_s.adopted) {
        _s.want_snapshot = true;
    }
}

// game.new_day on this machine.
function mt_sync_on_new_day(_ctx) {
    var _rt = __mt_rt();
    if (!_rt.online) { return; }
    var _s = mt_sync_state();
    if (mt_is_host()) {
        // Crops grew, weather rolled, shops restocked: everyone gets the new morning.
        _s.send_all = true;
        _s.grid = undefined;
        _s.last = {};   // the new morning replaces every game's world
    } else {
        // A guest cannot end the day alone; fall back in line with the host.
        _s.want_snapshot = true;
        _s.requested_frame = -100000;
    }
}

function mt_sync_save_guard(_ctx) {
    return mt_farm_save_guard();
}

// ---------------------------------------------------------------------------
// Snapshots: host side
// ---------------------------------------------------------------------------

function mt_sync_grid_data(_grid) {
    var _blob = create_grid_serialization_data(_grid);
    var _terrain = _blob[$ "terrain_buffer"];
    return {
        terrain: _terrain,
        data: {
            object_list: _blob.object_list,
            inventories: _blob.inventories,
            size_x: _blob.size_x,
            size_y: _blob.size_y,
            location_id: _blob.location_id,
            dyn_index: _blob.dyn_index,
        },
    };
}

// Start building a snapshot for `_to` (a peer id or MT_TO_ALL). Serializing the
// whole world in one frame froze the host for half a second whenever somebody
// joined, so it is done in slices over some frames (mt_sync_job_step).
// What changes meanwhile has a higher number than `ws` and is sent again when
// the guest reports the snapshot applied (`wa`), like any other late change.
function mt_sync_send_snapshot(_to) {
    var _s = mt_sync_state();
    mt_sync_job_drop();
    _s.snap_seq += 1;
    var _rooms = [];
    for (var _i = 0; _i < LocationId.LEN; _i++) {
        if (_i == LocationId.Dungeon || GRIDS[_i] == undefined || LOCATIONS[_i].serializable == false) { continue; }
        array_push(_rooms, { loc: _i, dyn: -1 });
    }
    var _dyn_count = DYNAMIC_GRIDS == undefined ? 0 : DYNAMIC_GRIDS.count();
    for (var _d = 0; _d < _dyn_count; _d++) { array_push(_rooms, { loc: -1, dyn: _d }); }
    var _ws = mt_sync_order_in_world(_s);
    // The animals as they are now, for whoever loads this world later. The oldest
    // of worlds with the same number: it tells rather too much than too little.
    try {
        var _bases = _s[$ "animal_bases"];
        if (_bases == undefined || _bases.cal != CALENDAR.time) { _bases = { cal: CALENDAR.time, at: {}, decor: {}, troughs: {} }; _s.animal_bases = _bases; }
        if (_bases.at[$ string(_ws)] == undefined) { _bases.at[$ string(_ws)] = mt_progress_animals_now(); _bases.decor[$ string(_ws)] = mt_ranch_decor_now(); _bases.troughs[$ string(_ws)] = mt_ranch_troughs_now(); }
    } catch (_ea) { mmapi_warn_rate_limited("mt_animal_base", MT_MOD, "could not note the animals: " + string(_ea)); }
    _s.job = {
        to: _to,
        n: _s.snap_seq,
        ws: _ws, // changes up to this number are already in here
        cal: CALENDAR.time,
        rooms: _rooms,
        next: 0,
        dyn_count: _dyn_count,
        dyn_here: mt_sync_interiors(),
        locations: [],          // JSON text of each part
        dyn: [],
        has_terrain: false,
        frames: 0,
        total_us: 0,
        worst_us: 0,
    };
}

// The shovel leaves the grass on the cell it digs, but no game can load grass on dug
// ground: the host would keep what the others lose. It goes here, as after a reload.
function mt_sync_drop_dug_grass(_grid, _data) {
    var _keep = [];
    for (var _i = 0; _i < array_length(_data.object_list); _i++) {
        var _o = _data.object_list[_i];
        var _ni = _o.top_left_y * _grid.dims.x + _o.top_left_x;
        if (_grid.node_terrain_ground_kind[_ni] == GroundKind.Grass || object_id_to_object_category(_grid.node_object_id[_ni]) != ObjectCategory.Grass
            || string_pos("grass", _o.object_id) == 0) {
            array_push(_keep, _o);
            continue;
        }
        erase_object_node(_grid, _ni);
        // The scan tells it where the host stands on the farm.
        if (_grid != GRID) { mt_sync_publish({ t: "wd", g: mt_sync_grid_ref(_grid), x: _o.top_left_x, y: _o.top_left_y }); }
    }
    _data.object_list = _keep;
}

// How many buildings have an inside now (a removed one leaves an empty place).
function mt_sync_interiors() {
    var _n = 0;
    if (DYNAMIC_GRIDS == undefined) { return 0; }
    for (var _i = 0; _i < DYNAMIC_GRIDS.count(); _i++) { if (DYNAMIC_GRIDS.try_get(_i) != undefined) { _n += 1; } }
    return _n;
}

function mt_sync_job_drop() {
    mt_sync_state().job = undefined;
}

// Whether a snapshot for this peer is being built.
function mt_sync_job_for(_id) {
    var _job = mt_sync_state()[$ "job"];
    return _job != undefined && (_job.to == MT_TO_ALL || _job.to == _id);
}

// One frame's share of the snapshot.
function mt_sync_job_step() {
    var _rt = __mt_rt();
    var _s = mt_sync_state();
    var _job = _s[$ "job"];
    if (_job == undefined) { return; }
    if (array_length(_rt.peer_ids) == 0 || (_job.to != MT_TO_ALL && mt_peer(_job.to) == undefined)) {
        mt_sync_job_drop();
        return;
    }
    // Another day, or a building came or went: the parts would not fit together.
    var _dyn_now = DYNAMIC_GRIDS == undefined ? 0 : DYNAMIC_GRIDS.count();
    if (_job.cal != CALENDAR.time || _job.dyn_count != _dyn_now || _job.dyn_here != mt_sync_interiors()) {
        mt_sync_send_snapshot(_job.to);
        return;
    }
    var _started = get_timer();
    while (_job.next < array_length(_job.rooms) && get_timer() - _started < MT_SYNC_JOB_BUDGET_US) {
        var _part = _job.rooms[_job.next];
        var _grid = _part.dyn >= 0 ? DYNAMIC_GRIDS.get(_part.dyn) : GRIDS[_part.loc];
        // The farm has a terrain buffer, which only the game's own code writes
        // in one go; every other room can stop in the middle.
        if (_part.loc != LocationId.Farm) {
            var _text = _grid == undefined ? "0" : mt_sync_job_room(_job, _grid, _part.loc, _started + MT_SYNC_JOB_BUDGET_US);
            if (_text == undefined) { break; }      // on with it next frame
            _job.next += 1;
            if (_part.dyn >= 0) { array_push(_job.dyn, _text); }
            else { array_push(_job.locations, "{\"loc\":" + string(_part.loc) + ",\"data\":" + _text + "}"); }
            continue;
        }
        _job.next += 1;
        var _entry = mt_sync_grid_data(GRIDS[_part.loc]);
        mt_sync_drop_dug_grass(GRIDS[_part.loc], _entry.data);
        if (_entry.terrain != undefined) {
            if (_part.loc == LocationId.Farm && !_job.has_terrain) {
                buffer_save(_entry.terrain, _rt.dir + "/blob_out_" + string(_job.n) + "_terrain.bin");
                _job.has_terrain = true;
            }
            buffer_delete(_entry.terrain);
        }
        array_push(_job.locations, json_stringify({ loc: _part.loc, data: mt_dev_snapshot_data(_part.loc, _entry.data) }));
    }
    var _finished = _job.next >= array_length(_job.rooms) && get_timer() - _started < MT_SYNC_JOB_BUDGET_US;
    if (_finished) { mt_sync_job_finish(_job); }
    var _us = get_timer() - _started;
    _job.frames += 1;
    _job.total_us += _us;
    _job.worst_us = max(_job.worst_us, _us);
    if (_finished) {
        mt_sync_job_drop();
        _s.job_worst_us = _job.worst_us;
        mt_log("sent world snapshot " + string(_job.n) + " (" + string(array_length(_job.locations)) + " locations, "
            + string(array_length(_job.dyn)) + " interiors, " + string(round(_job.bytes / 1024)) + " KB) in " + string(round(_job.total_us / 1000))
            + " ms over " + string(_job.frames) + " frames, longest " + string(round(_job.worst_us / 1000)) + " ms");
    }
}

// Serialize a room as the game's create_grid_serialization_data does (same
// order, same object code), a few columns at a time. Returns its JSON text, or
// undefined while there is more to do. That function marks a done object in
// `last_update`, which the game itself writes every frame: over several frames
// an object's root is remembered here instead.
function mt_sync_job_room(_job, _grid, _loc, _until) {
    var _r = _job[$ "room"];
    if (_r == undefined || _r.grid != _grid) {
        _r = { grid: _grid, done: {}, rugs_done: {}, xx: 0, objects: [], inventories: List() };
        _job.room = _r;
    }
    var _w = _grid.dims.x;
    var _len = _w * _grid.dims.y;
    var _ids = _grid.node_object_id;
    var _parents = _grid.node_parent;
    var _rugs = _grid.node_rug_id;
    var _rug_parents = _grid.node_rug_parent;
    while (_r.xx < _w) {
        for (var _ni = _r.xx; _ni < _len; _ni += _w) {
            if (_ids[_ni] != undefined) { mt_sync_job_object(_r, _r.done, _parents[_ni]); }
            if (_rugs[_ni] != undefined) { mt_sync_job_object(_r, _r.rugs_done, _rug_parents[_ni]); }
        }
        _r.xx += 1;
        if (_r.xx < _w && get_timer() >= _until) { return undefined; }
    }
    _job.room = undefined;
    var _tail = {
        inventories: _r.inventories.to_array(),
        size_x: _w,
        size_y: _grid.dims.y,
        location_id: location_id_to_string(_grid.location_id),
        dyn_index: _grid.dyn_index == undefined ? -1 : _grid.dyn_index,
    };
    var _bad = mt_dev_snapshot_data(_loc, _tail);
    if (_bad != _tail) { return json_stringify(_bad); }
    var _text = json_stringify(_tail);
    return "{\"object_list\":" + mt_sync_json_list(_r.objects) + "," + string_copy(_text, 2, string_length(_text) - 1);
}

function mt_sync_job_object(_r, _done, _parent) {
    // With its kind: two objects can have the same root cell, which neither covers.
    var _key = string(_parent.top_left_x) + ":" + string(_parent.top_left_y) + ":" + string(_parent.object_id);
    if (_done[$ _key] != undefined) { return; }
    _done[$ _key] = true;
    array_push(_r.objects, json_stringify(create_grid_object_serialization_data(_parent, _r.inventories)));
}

function mt_sync_json_list(_parts) {
    var _out = "[";
    for (var _i = 0; _i < array_length(_parts); _i++) { _out += (_i == 0 ? "" : ",") + _parts[_i]; }
    return _out + "]";
}

// Every room is in: add what is not in a room, and hand the files over.
function mt_sync_job_finish(_job) {
    // The animal daycare is world state saved in gamedata; the game's own serializer (X43).
    var _daycare = [];
    try { _daycare = serialize_daycare(); } catch (_ed) { mt_warn("snapshot: daycare failed: " + string(_ed)); }

    var _head = json_stringify({
        v: 1,
        cal: CALENDAR.time,
        // The day of the others goes on while the host's has ended.
        clk: mt_world_state().st_active ? mt_world_state().st : CLOCK.time,
        weather: WEATHER.serialize(),
        farm_expanded: FARM_EXPANDED,
        home_upgrade: DECOR.size_upgrade,
        upper_floor: DECOR.upper_floor == true,
        home_look: DECOR.variant ?? -1,
        daycare: _daycare,
        floorings: DECOR.serialize_floorings(),
        wallpapers: DECOR.serialize_wallpapers(),
        max_dungeon: MAXIMUM_REACHED_DUNGEON_LEVEL,
        ws: _job.ws,
    });
    // The rooms are text already: put them before the closing brace.
    var _json = string_copy(_head, 1, string_length(_head) - 1)
        + ",\"locations\":" + mt_sync_json_list(_job.locations) + ",\"dyn\":" + mt_sync_json_list(_job.dyn) + "}";
    _job.bytes = string_byte_length(_json);
    var _file = "blob_out_" + string(_job.n) + "_world.json";
    save_text_file(__mt_rt().dir + "/" + _file, _json);

    if (_job.has_terrain) {
        mt_send_link({ t: "blob", to: _job.to, kind: "terrain", file: "blob_out_" + string(_job.n) + "_terrain.bin", meta: { snap: _job.n } });
    }
    mt_send_link({ t: "blob", to: _job.to, kind: "world", file: _file, meta: { snap: _job.n, terrain: _job.has_terrain ? 1 : 0 } });
}

// ---------------------------------------------------------------------------
// Snapshots: guest side
// ---------------------------------------------------------------------------

function mt_sync_on_blob(_d) {
    var _rt = __mt_rt();
    var _s = mt_sync_state();
    var _path = _rt.dir + "/" + string(_d[$ "file"]);
    var _meta = _d[$ "meta"];
    if (_d[$ "from"] != _rt.host_id || !mt_is_guest() || !is_struct(_meta)) {
        try { file_delete(_path); } catch (_e) {}
        return;
    }
    var _snap = _meta[$ "snap"];
    if (is_numeric(_snap) && _snap <= (_s[$ "last_snap"] ?? 0)) {
        // Already applied (or older than what we applied): do not load it again.
        try { file_delete(_path); } catch (_e3) {}
        return;
    }
    if (_s.pending[$ "snap"] != _snap) {
        mt_sync_drop_pending();
        _s.pending = { snap: _snap, world: undefined, terrain: undefined, need_terrain: undefined };
    }
    if (_d[$ "kind"] == "terrain") {
        _s.pending.terrain = _path;
    } else if (_d[$ "kind"] == "world") {
        _s.pending.world = _path;
        _s.pending.need_terrain = _meta[$ "terrain"] == 1;
    }
}

function mt_sync_drop_pending() {
    var _s = mt_sync_state();
    mt_sync_stage_drop();
    var _p = _s.pending;
    try {
        if (_p[$ "world"] != undefined && file_exists(_p.world)) { file_delete(_p.world); }
        if (_p[$ "terrain"] != undefined && file_exists(_p.terrain)) { file_delete(_p.terrain); }
    } catch (_e) {}
    _s.pending = {};
}

// Keep a copy of the guest's own save before its world is replaced.
function mt_sync_backup_save() {
    var _s = mt_sync_state();
    if (_s.backed_up) { return; }
    try {
        var _path = Game.last_serde_path;
        if (!is_string(_path) || !file_exists(_path)) { return; }
        var _dir = mmapi_config_dir(MT_MOD) + "/backups";
        if (!directory_exists(_dir)) { directory_create(_dir); }
        var _dest = _dir + "/" + filename_name(_path);
        // This backup represents the guest's original farm. It must survive
        // later reconnects, when the active save already contains the host's.
        if (file_exists(_dest)) {
            _s.backed_up = true;
            mt_log("preserved existing save backup " + _dest);
            return;
        }
        file_copy(_path, _dest);   // returns nothing in this runtime: check the file itself
        if (!file_exists(_dest)) {
            mt_warn("could not verify save backup at " + _dest);
            return;
        }
        _s.backed_up = true;
        mt_log("backed up " + _path + " before adopting the host's world");
    } catch (_e) {
        mt_warn("could not back up the save: " + string(_e));
    }
}

function mt_sync_inventories(_arr) {
    var _out = [];
    if (!is_array(_arr)) { return _out; }
    for (var _i = 0; _i < array_length(_arr); _i++) {
        var _inv = Inventory(array_length(_arr[_i]));
        _inv.deserialize(_arr[_i]);
        array_push(_out, _inv);
    }
    return _out;
}

// Every grid the game holds now: the locations and the interiors.
function mt_sync_current_grids() {
    var _out = [];
    try {
        if (GRIDS != undefined) {
            for (var _i = 0; _i < array_length(GRIDS); _i++) {
                if (GRIDS[_i] != undefined && _i != LocationId.Dungeon) { array_push(_out, GRIDS[_i]); }
            }
        }
        if (DYNAMIC_GRIDS != undefined) {
            for (var _j = 0; _j < DYNAMIC_GRIDS.count(); _j++) {
                var _g = DYNAMIC_GRIDS.try_get(_j);
                if (_g != undefined) { array_push(_out, _g); }
            }
        }
    } catch (_e) {}
    return _out;
}

// Is this node the one standing at its own top-left cell in this grid?
function mt_sync_node_in_grid(_grid, _node) {
    var _x = _node.top_left_x;
    var _y = _node.top_left_y;
    if (!is_numeric(_x) || !is_numeric(_y) || _x < 0 || _y < 0 || _x >= _grid.dims.x || _y >= _grid.dims.y) { return false; }
    return _grid.node_parent[_grid.node_index_for_cell(_x, _y)] == _node;
}

// Is this node in a grid of the world now?
// What stands in the room itself: the table, for a chest on it.
function mt_sync_room_node(_node) {
    for (var _i = 0; _i < 4; _i++) {
        var _pg = _node[$ "parent_grid"];
        if (_pg == undefined || _pg[$ "parent_node"] == undefined) { break; }
        _node = _pg.parent_node;
    }
    return _node;
}

function mt_sync_node_live(_node) {
    _node = mt_sync_room_node(_node);
    var _grids = mt_sync_current_grids();
    for (var _i = 0; _i < array_length(_grids); _i++) {
        if (mt_sync_node_in_grid(_grids[_i], _node)) { return true; }
    }
    return false;
}

// The game takes a node out of STORAGE_NODES and FACTORIES only when it erases
// it. A snapshot throws whole grids away, so take what stood in them out here;
// otherwise crafting counts chests that no longer exist (X58).
function mt_sync_forget_replaced(_old) {
    try {
        var _gone = [];
        for (var _i = 0; _i < array_length(_old); _i++) {
            var _g = _old[_i];
            var _kept = (_g.location_id < LocationId.LEN && GRIDS[_g.location_id] == _g);
            if (!_kept && DYNAMIC_GRIDS != undefined) {
                for (var _j = 0; _j < DYNAMIC_GRIDS.count(); _j++) { if (DYNAMIC_GRIDS.try_get(_j) == _g) { _kept = true; } }
            }
            if (!_kept) { array_push(_gone, _g); }
        }
        var _lists = [STORAGE_NODES, FACTORIES];
        for (var _l = 0; _l < 2; _l++) {
            var _list = _lists[_l];
            if (_list == undefined) { continue; }
            for (var _k = _list.count() - 1; _k >= 0; _k--) {
                var _node = mt_sync_room_node(_list.get(_k));
                for (var _m = 0; _m < array_length(_gone); _m++) {
                    if (mt_sync_node_in_grid(_gone[_m], _node)) { _list.remove(_k); break; }
                }
            }
        }
    } catch (_e) {
        mmapi_warn_rate_limited("mt_sync_forget", MT_MOD, "could not drop the replaced grids' nodes: " + string(_e));
    }
}

// --- Loading a world without stopping the game --------------------------------------
//
// Building all the places anew takes half a second. The ones with nothing special
// about them are built beside the old world, a few milliseconds a frame, and
// everything is swapped at once (mt_sync_apply_snapshot).
#macro MT_STAGE_US 5000

function mt_sync_stage_later(_loc) {
    // These touch more than their own place while they are built.
    return _loc == LocationId.PlayerHome || _loc == LocationId.PriestessQuarters;
}

function mt_sync_stage_drop() {
    var _s = mt_sync_state();
    var _g = _s[$ "stage"];
    _s.stage = undefined;
    if (_g != undefined && _g.buffer != undefined) { buffer_delete(_g.buffer); }
}

// The chests and machines of the new world, out of the game's own lists again.
function mt_sync_stage_lists(_g, _chests, _plants) {
    while (STORAGE_NODES.count() > _chests) { array_push(_g.chests, STORAGE_NODES.get(_chests)); STORAGE_NODES.remove(_chests); }
    while (FACTORIES.count() > _plants) { array_push(_g.plants, FACTORIES.get(_plants)); FACTORIES.remove(_plants); }
}

// The ground under the townsfolk's crops is watered soil. The game's load_npc_farms
// looks for them at every cell of the map (70 ms in the town); the list has them all.
function mt_sync_npc_crops(_grid, _list) {
    if (LOCATIONS[_grid.location_id].npc_farm == false) { return; }
    for (var _i = 0; _i < array_length(_list); _i++) {
        var _id = try_string_to_object_id(_list[_i].object_id);
        if (_id == undefined || object_id_to_object_category(_id) != ObjectCategory.Crop) { continue; }
        for (var _c = 0; _c < 4; _c++) {
            var _x = _list[_i].top_left_x + _c % 2;
            var _y = _list[_i].top_left_y + _c div 2;
            var _ni = _grid.node_index_for_cell(_x, _y);
            if (!has_flag(_grid.node_flags[_ni], TileFlag.NpcFarm) || _grid.node_object_id[_ni] != _id) { continue; }
            _grid.write_ground(_x, _y, GroundKind.Soil, function(_g, _n) { _g.node_terrain_is_watered[_n] = true; });
        }
    }
}

// The farm's ground as the game saves it: block after block of 2x2 cells, down each
// column; a kind, and for ground what it is, whether it is wet and which picture.
function mt_sync_stage_soil(_f, _buffer, _until) {
    var _size = buffer_get_size(_buffer);
    var _high = ceil(_f.grid.dims.y / 2);
    while (_f.byte < _size) {
        if (get_timer() >= _until) { return false; }
        repeat (40) {
            var _x = (_f.block div _high) * 2;
            var _y = (_f.block % _high) * 2;
            if (_f.byte >= _size || _x >= _f.grid.dims.x) { return true; }
            _f.block += 1;
            _f.byte += 1;
            var _kind = serialized_to_terrain_kind(buffer_read(_buffer, buffer_u8));
            if (_kind == TerrainKind.Water) { _f.grid.write_water(_x, _y); }
            if (_kind != TerrainKind.Ground) { continue; }
            _f.byte += 3;
            var _ground = serialized_to_ground_kind(buffer_read(_buffer, buffer_u8));
            var _wet = buffer_read(_buffer, buffer_u8) == 1 && _ground == GroundKind.Soil;
            var _look = serialized_to_main_exterior_tile_indexes(buffer_read(_buffer, buffer_u8));
            _f.grid.write_ground(_x, _y, _ground, function(_g, _n, _w, _l) {
                _g.node_terrain_is_watered[_n] = _w;
                _g.node_terrain_variant[_n] = _l;
            }, [_wet, _look]);
        }
    }
    return true;
}

// The new farm, a portion a frame. Its buildings wait for the swap: they need the
// insides (DYNAMIC_GRIDS) of the new world. True when it is as far as it gets.
function mt_sync_stage_farm(_g, _data, _until) {
    var _f = _g[$ "farm"];
    if (_f == undefined) {
        _g.farm_chests = array_length(_g.chests);
        _g.farm_plants = array_length(_g.plants);
        // Loading replaces the entries of the list it is given: a copy, so that the
        // swap can still load the farm itself if this fails.
        var _inv = [];
        array_copy(_inv, 0, _data.inventories, 0, array_length(_data.inventories));
        _f = { grid: initialize_grid(LocationId.Farm), step: 0, at: 0, block: 0, byte: 0, buildings: [], inv: _inv };
        _g.farm = _f;
        return false;
    }
    if (_f.step == 0) {
        room_data_initialize_post_init_flags(location_id_to_gm_room(LocationId.Farm), _f.grid.node_flags);
        _f.grid.load({ inventories: _f.inv, object_list: [] }, undefined);
        if (_g.buffer != undefined) { buffer_seek(_g.buffer, buffer_seek_start, 0); }
        _f.step = 1;
        return false;
    }
    if (_f.step == 1) {
        if (_g.buffer != undefined && !mt_sync_stage_soil(_f, _g.buffer, _until)) { return false; }
        _f.step = 2;
    }
    var _list = _data.object_list;
    while (_f.at < array_length(_list) && get_timer() < _until) {
        var _some = [];
        repeat (min(20, array_length(_list) - _f.at)) {
            var _o = _list[_f.at];
            _f.at += 1;
            var _id = try_string_to_object_id(_o.object_id);
            if (_id != undefined && object_id_to_object_category(_id) == ObjectCategory.Building) { array_push(_f.buildings, _o); }
            else { array_push(_some, _o); }
        }
        _f.grid.load_objects(_some, _f.inv);
    }
    return _f.at >= array_length(_list);
}

// Build the next places for up to `_us`. True when nothing is left to build.
function mt_sync_stage_step(_g, _us) {
    var _until = get_timer() + _us;
    var _list = _g.snap.locations;
    // What the game notes down in its own lists while it builds a place belongs to
    // the new world: kept apart until the swap, or crafting would count chests twice.
    var _forage = FORAGEABLES.candidate_positions;
    var _digs = ARCHAEOLOGY.dig_sites_per_room;
    FORAGEABLES.candidate_positions = _g.forage;
    ARCHAEOLOGY.dig_sites_per_room = _g.digs;
    var _t0 = get_timer();
    while (_g.at < array_length(_list) && get_timer() < _until) {
        var _entry = _list[_g.at];
        var _loc = _entry.loc;
        // The farm alone takes many frames.
        if (_loc != LocationId.Farm) { _g.at += 1; }
        if (!is_numeric(_loc) || _loc < 0 || _loc >= LocationId.LEN || _loc == LocationId.Dungeon || mt_sync_stage_later(_loc)) { continue; }
        var _chests = STORAGE_NODES.count();
        var _plants = FACTORIES.count();
        try {
            if (_loc == LocationId.Farm) {
                if (mt_sync_stage_farm(_g, _entry.data, _until)) { _g.at += 1; }
                mt_sync_stage_lists(_g, _chests, _plants);
                continue;
            }
            var _grid = initialize_grid(_loc);
            _grid.load(_entry.data, undefined);
            mt_sync_npc_crops(_grid, _entry.data.object_list);
            _grid.is_setup = true;
            _g.grids[$ string(_loc)] = _grid;
        } catch (_e) {
            // Tried again, and told, at the swap.
            mt_warn("snapshot: " + mt_sync_location_name(_loc) + " not built ahead: " + string(_e));
            if (_loc == LocationId.Farm) {
                // Without what the half-built farm noted down.
                _g.at += 1;
                mt_sync_stage_lists(_g, _chests, _plants);
                array_resize(_g.chests, _g.farm_chests);
                array_resize(_g.plants, _g.farm_plants);
                _g.digs[LocationId.Farm] = undefined;
                _g.farm = undefined;
            }
        }
        mt_sync_stage_lists(_g, _chests, _plants);
    }
    FORAGEABLES.candidate_positions = _forage;
    ARCHAEOLOGY.dig_sites_per_room = _digs;
    _g.longest = max(_g.longest, get_timer() - _t0);
    _g.frames += 1;
    return _g.at >= array_length(_list);
}

function mt_sync_apply_snapshot(_snap, _terrain_buffer, _stage = undefined) {
    var _started = get_timer();
    mt_sync_backup_save();
    var _os = mt_sync_state();
    if (is_numeric(_snap[$ "ws"])) { _os.seen = _snap.ws; }
    _os.retry = [];
    _os.far_sigs = {};

    // Farm animals hold references into the grids that are about to go away.
    with (obj_player_animal) { instance_destroy(); }
    var _old_grids = mt_sync_current_grids();

    // initialize_grid appends each room's forage and dig-site positions to
    // global lists that are never reset: start them empty, so they do not grow
    // by one copy of the world every time a snapshot is applied (X58).
    try {
        FORAGEABLES.candidate_positions = _stage != undefined ? _stage.forage : array_create(LocationId.LEN, undefined);
        ARCHAEOLOGY.dig_sites_per_room = _stage != undefined ? _stage.digs : array_create(LocationId.LEN, undefined);
    } catch (_e0) {
        mmapi_warn_rate_limited("mt_sync_forage", MT_MOD, "could not reset the forage lists: " + string(_e0));
    }

    var _dyn = _snap[$ "dyn"];
    if (is_array(_dyn)) {
        var _count = array_length(_dyn);
        DYNAMIC_GRIDS = ListFromArray(array_create(_count, undefined));
        for (var _d = 0; _d < _count; _d++) {
            var _entry = _dyn[_d];
            if (!is_struct(_entry)) { continue; }
            try {
                var _dgrid = initialize_grid(string_to_location_id(_entry.location_id), _entry.dyn_index == -1 ? undefined : _entry.dyn_index);
                DYNAMIC_GRIDS.set(_d, _dgrid);
                _dgrid.load(_entry);
                _dgrid.is_setup = true;
            } catch (_e) {
                mt_warn("snapshot: interior " + string(_d) + " failed: " + string(_e));
            }
        }
    }

    var _home_upgrade = _snap[$ "home_upgrade"];
    // The second floor is bought once for the shared house (X47).
    if (_snap[$ "upper_floor"] != undefined) { DECOR.upper_floor = _snap.upper_floor == true; }
    if (is_numeric(_snap[$ "home_look"]) && _snap.home_look >= 0 && _snap.home_look < HomeVariant.LEN) { DECOR.variant = _snap.home_look; }
    // The host's daycare list replaces the guest's (X43); the coops come with the locations.
    if (is_array(_snap[$ "daycare"])) {
        try { DAYCARE = deserialize_daycare(_snap.daycare); } catch (_edc) { mt_warn("snapshot: daycare failed: " + string(_edc)); }
    }
    var _locations = _snap.locations;
    var _applied = 0;
    var _failed = [];
    for (var _i = 0; _i < array_length(_locations); _i++) {
        var _loc = _locations[_i].loc;
        var _data = _locations[_i].data;
        if (!is_numeric(_loc) || _loc < 0 || _loc >= LocationId.LEN || _loc == LocationId.Dungeon) { continue; }
        var _ahead = _stage == undefined ? undefined : _stage.grids[$ string(_loc)];
        if (_ahead != undefined) { GRIDS[_loc] = _ahead; _applied += 1; continue; }
        try {
            var _begun = _loc == LocationId.Farm && _stage != undefined ? _stage[$ "farm"] : undefined;
            if (_begun != undefined) {
                _begun.grid.load_objects(_begun.buildings, _begun.inv);
                if (_begun.grid.ocarina != undefined) { _begun.grid.ocarina.sound_idx = undefined; }
                mt_sync_npc_crops(_begun.grid, _data.object_list);
                _begun.grid.is_setup = true;
                GRIDS[_loc] = _begun.grid;
                _applied += 1;
                continue;
            }
            // Mirrors the grid section of the game's own load_game().
            var _grid = initialize_grid(_loc);
            if (_loc == LocationId.PlayerHome) {
                DECOR.size_upgrade = -1;
                DECOR.apply_house_upgrade(_grid, _home_upgrade == undefined ? HomeUpgrade.Small : _home_upgrade);
            }
            if (_loc == LocationId.Farm) {
                room_data_initialize_post_init_flags(location_id_to_gm_room(_grid.location_id), _grid.node_flags);
            } else if (_loc == LocationId.PriestessQuarters) {
                setup_priestess_quarters(_grid);
            }
            _grid.load(_data, _loc == LocationId.Farm ? _terrain_buffer : undefined);
            load_npc_farms(_grid);
            _grid.is_setup = true;
            GRIDS[_loc] = _grid;
            _applied += 1;
        } catch (_e2) {
            array_push(_failed, mt_sync_location_name(_loc));
            mt_warn("snapshot: location " + mt_sync_location_name(_loc) + " failed: " + string(_e2));
        }
    }
    if (_stage != undefined) {
        for (var _sc = 0; _sc < array_length(_stage.chests); _sc++) { STORAGE_NODES.push(_stage.chests[_sc]); }
        for (var _sf = 0; _sf < array_length(_stage.plants); _sf++) { FACTORIES.push(_stage.plants[_sf]); }
    }
    mt_sync_forget_replaced(_old_grids);
    global.__buildings = undefined;

    try {
        if (_snap[$ "farm_expanded"] != undefined) {
            FARM_EXPANDED = _snap.farm_expanded;
            // The game blocks the entry to the unbought field while loading
            // the farm (`setup_expansion_blockers`); the snapshot's farm grid
            // is new, so block it again here (TODO 1d).
            if (FARM_EXPANDED == false && GRIDS[LocationId.Farm] != undefined) { setup_expansion_blockers(GRIDS[LocationId.Farm]); }
        }
        if (_snap[$ "floorings"] != undefined) { DECOR.floorings = deserialize_floorings(_snap.floorings); }
        if (_snap[$ "wallpapers"] != undefined) { DECOR.wallpapers = deserialize_wallpapers(_snap.wallpapers); }
        mt_progress_apply_depth(_snap[$ "max_dungeon"]);
        if (is_numeric(_snap[$ "cal"])) {
            var _days_before = mt_sync_day_number(CALENDAR.time);
            CALENDAR.time = _snap.cal;
            if (mt_sync_day_number(CALENDAR.time) > _days_before) { mt_sync_catch_up_morning(_days_before); }
        }
        if (is_numeric(_snap[$ "clk"])) { CLOCK.time = int64(_snap.clk); }
        if (_snap[$ "weather"] != undefined) {
            WEATHER.deserialize(_snap.weather);
            WEATHER.set_weather(WEATHER.weather);
        }
    } catch (_e3) {
        mt_warn("snapshot: world header failed: " + string(_e3));
    }

    mt_dev_check_apply_throws();

    mt_sync_enter_again();

    var _s = mt_sync_state();
    if (_applied < array_length(_locations)) {
        // Part of the world did not load: do not treat it as adopted, ask again.
        mt_warn("world snapshot only partly applied (" + string(_applied) + "/" + string(array_length(_locations))
            + "), failed: " + string(_failed));
        mt_sync_apply_failed(array_length(_failed) > 0 ? string(_failed[0]) : "unknown place");
        return;
    }
    _s.apply_failures = 0;
    _s.adopted = true;
    var _got = __mt_rt()[$ "tree_got"];
    if (_got != undefined && _got.day == CALENDAR.time) { mt_send(MT_TO_HOST, _got); }
    _s.applied += 1;
    // The first look at its animals now, not up to a second later: what a player does
    // with one before that look would not be told.
    try { mt_progress_animals_scan(); } catch (_ean) { mmapi_warn_rate_limited("mt_sync_animals", MT_MOD, "animals: " + string(_ean)); }
    _s.grid = undefined;    // re-baseline change detection against the new grid
    mt_log("applied world snapshot (" + string(_applied) + "/" + string(array_length(_locations)) + " locations) in "
        + string(round((get_timer() - _started) / 1000)) + " ms"
        + (_stage == undefined ? "" : ", after " + string(_stage.frames) + " frames of up to " + string(round(_stage.longest / 1000)) + " ms"));
    _os.apply_us = get_timer() - _started;
}

// Re-enter the room we are standing in so it is rebuilt from its grid.
function mt_sync_enter_again() {
    var _was = GRID;
    if (_was != undefined && _was.location_id != LocationId.Dungeon) {
        var _dyn_index = _was.dyn_index;
        var _target = undefined;
        if (_dyn_index != undefined) {
            // try_get: the host's world may have fewer interiors (V7).
            _target = DYNAMIC_GRIDS.try_get(_dyn_index);
            if (_target == undefined || _target.location_id != _was.location_id) {
                // The interior we stood in does not exist in the host's world.
                _dyn_index = undefined;
                _target = GRIDS[LocationId.Farm];
            }
        } else {
            _target = GRIDS[_was.location_id];
        }
        // GRID itself is left alone: the room swap installs the new grid, and
        // until then the player must keep colliding with objects that still
        // have renderers.
        var _itinerary = TaxiItinerary(location_id_to_gm_room(_target.location_id), _dyn_index);
        _itinerary.set_instant(true);
        if (_target.location_id == _was.location_id) {
            var _pos = mt_sync_free_spot(_target, obj_ari.x, obj_ari.y);
            _itinerary.set_exact_position(_pos.x, _pos.y);
            _itinerary.set_arrival_callback(mt_sync_after_taxi, [_pos.x, _pos.y, obj_ari.dir]);
        }
        TAXI.taxi_player(_itinerary);
    }
}

// Days since the farm began. The game's `get_days` starts again every season.
function mt_sync_day_number(_time) {
    return _time div days(1);
}

// A snapshot could not be applied (in part, or it threw half way): the world
// here is not the host's. Ask again, but the same data fails the same way
// every time (N7), so only three times.
// The snapshot moved this game to a later day than its own (a farmhand who
// joins or comes back after the host played days alone). This game ran no new
// day for them, so do the player's own half of the morning once: the daily
// flags `Ari.on_new_day` clears, the festival's quest and the mailbox
// (TODO.md, recommendation 11). Letters tied to one skipped day (birthdays)
// are not made up.
function mt_sync_catch_up_morning(_days_before = undefined) {
    try {
        ARI.has_seen_treasure_level_today = false;
        ARI.has_seen_ritual_level_today = false;
        ARI.has_seen_arena_level_today = false;
        ARI.has_gossiped_today = false;
        ARI.used_object_today = array_bool(ObjectId.LEN);
    } catch (_e1) { mmapi_warn_rate_limited("mt_catch_up_flags", MT_MOD, "daily flags catch-up failed: " + string(_e1)); }
    // Gone since the day of a festival, or over New Year: what those days' ends clear.
    if (is_numeric(_days_before)) {
        try { mt_sync_catch_up_festivals(_days_before); } catch (_ef) { mmapi_warn_rate_limited("mt_catch_up_quests", MT_MOD, "past festivals: " + string(_ef)); }
        if (get_years(days(_days_before)) != get_years(CALENDAR.time)) { new_year(); }
    }
    try { festival_new_day(); } catch (_e2) { mmapi_warn_rate_limited("mt_catch_up_festival", MT_MOD, "festival catch-up failed: " + string(_e2)); }
    // Letters tied to one day (birthdays): look at each skipped day, up to a
    // season back, with the calendar set to it, then put the date back.
    if (is_numeric(_days_before)) {
        var _final = CALENDAR.time;
        try {
            var _today = mt_sync_day_number(_final);
            for (var _d = max(_days_before + 1, _today - 28); _d < _today; _d++) {
                CALENDAR.time = days(_d);
                ARI.inbox.on_new_day();
            }
        } catch (_e4) { mmapi_warn_rate_limited("mt_catch_up_days", MT_MOD, "skipped days catch-up failed: " + string(_e4)); }
        CALENDAR.time = _final;
    }
    try { ARI.inbox.on_new_day(); } catch (_e3) { mmapi_warn_rate_limited("mt_catch_up_inbox", MT_MOD, "mailbox catch-up failed: " + string(_e3)); }
    // Away on the morning of the own wedding: the game looks for that day only, and
    // would leave the player engaged for ever. The next day that will do instead.
    try {
        if (ARI.fiance() != undefined && ARI.wedding_date != undefined && ARI.wedding_date <= CALENDAR.time) {
            for (var _w = 1; _w <= 28; _w++) {
                var _wd = days(mt_sync_day_number(CALENDAR.time) + _w);
                if (date_eligible_for_wedding(_wd)) { ARI.wedding_date = _wd; mt_ui_toast("Your wedding was put off: you were away"); break; }
            }
        }
    } catch (_ew) { mmapi_warn_rate_limited("mt_catch_up_wedding", MT_MOD, "could not put off the wedding: " + string(_ew)); }
    // The Saturday market and the Inn's menu belong to the day too.
    try { SATURDAY_MARKET.on_new_day(undefined); INN_STOCK = create_store_stock(Store.Inn); }
    catch (_e5) { mmapi_warn_rate_limited("mt_catch_up_stores", MT_MOD, "market catch-up failed: " + string(_e5)); }
    mt_log("snapshot moved this game to a later day: ran the morning's player steps once");
}

// As `Festival.end_day` does for the player: the quest is over. Without its rewards, and
// without taking what it asks for out of the farm's chests.
function mt_sync_catch_up_festivals(_days_before) {
    ARI.festival_date_partner = undefined;
    var _now = CALENDAR.time;
    var _today = mt_sync_day_number(_now);
    try {
        for (var _d = max(_days_before, _today - 112); _d < _today; _d++) {
            CALENDAR.time = days(_d);
            for (var _i = 0; _i < FestivalId.LEN; _i++) {
                var _f = FESTIVALS[_i];
                if (!_f.prototype.implemented || !_f.is_today() || !QUEST_LOG.active.contains_key(_f.prototype.associated_quest)) { continue; }
                var _q = QUEST_LOG.active.get(_f.prototype.associated_quest);
                _q.current_stage = _q.quest.tasks.count();
                QUEST_LOG.complete(_f.prototype.associated_quest);
            }
        }
    } catch (_e) { mmapi_warn_rate_limited("mt_catch_up_quests", MT_MOD, "past festivals: " + string(_e)); }
    CALENDAR.time = _now;
}

function mt_sync_apply_failed(_where) {
    var _s = mt_sync_state();
    _s.adopted = false;
    _s.apply_failures = (_s[$ "apply_failures"] ?? 0) + 1;
    mt_warn("could not load the host's world (" + _where + "), attempt " + string(_s.apply_failures));
    if (_s.apply_failures >= 3) {
        _s.want_snapshot = false;
        _s.gave_up = true;
        mt_farm_world_unloadable(_where);
        return;
    }
    _s.want_snapshot = true;
    _s.requested_frame = -100000;
}

function mt_sync_after_taxi(_x, _y, _dir) {
    if (!instance_exists(obj_ari)) { return; }
    obj_ari.x = _x;
    obj_ari.y = _y;
    obj_ari.face_dir(_dir);
}

// Can the player stand at (x, y) of `_grid`? The four corners of its feet must be
// clear, as the game's own walking checks them.
function mt_sync_spot_clear(_grid, _x, _y) {
    var _xs = [_x - 4, _x + 4];
    var _ys = [_y - 4, _y + 3];
    if (instance_exists(obj_ari)) {
        _xs = [_x + obj_ari.bbox_left - obj_ari.x, _x + obj_ari.bbox_right - obj_ari.x];
        _ys = [_y + obj_ari.bbox_top - obj_ari.y, _y + obj_ari.bbox_bottom - obj_ari.y];
    }
    for (var _i = 0; _i < 2; _i++) {
        for (var _j = 0; _j < 2; _j++) {
            var _ni = _grid.try_node_index_for_room_position(_xs[_i], _ys[_j]);
            if (_ni == undefined || _grid.node_collideable[_ni]) { return false; }
        }
    }
    return true;
}

// And walk away from there? Outside the walls of a room the floor is clear too,
// and so is a gap between two pieces of furniture: count the steps that can be made.
#macro MT_SPOT_STEPS 60

function mt_sync_spot_open(_grid, _x, _y) {
    if (!mt_sync_spot_clear(_grid, _x, _y)) { return false; }
    var _todo = [[_x, _y]];
    var _seen = {};
    _seen[$ string(_x) + "," + string(_y)] = true;
    for (var _i = 0; _i < array_length(_todo); _i++) {
        if (array_length(_todo) >= MT_SPOT_STEPS) { return true; }
        var _at = _todo[_i];
        for (var _d = 0; _d < 4; _d++) {
            var _nx = _at[0] + (_d == 0 ? 8 : (_d == 1 ? -8 : 0));
            var _ny = _at[1] + (_d == 2 ? 8 : (_d == 3 ? -8 : 0));
            var _k = string(_nx) + "," + string(_ny);
            if (_seen[$ _k] == true) { continue; }
            _seen[$ _k] = true;
            if (mt_sync_spot_clear(_grid, _nx, _ny)) { array_push(_todo, [_nx, _ny]); }
        }
    }
    return false;
}

// Where the player can stand: here, if it is free (the host may have built
// something), else the nearest place it can walk away from, else the place the
// game itself puts a player who is stuck.
function mt_sync_free_spot(_grid, _x, _y) {
    for (var _r = 0; _r <= 96; _r += 8) {
        for (var _dy = _r; _dy >= -_r; _dy -= 8) {
            for (var _dx = -_r; _dx <= _r; _dx += 8) {
                if (_r > 0 && abs(_dx) != _r && abs(_dy) != _r) { continue; }
                if (mt_sync_spot_open(_grid, _x + _dx, _y + _dy)) { return { x: _x + _dx, y: _y + _dy }; }
            }
        }
    }
    var _safe = is_home_location(_grid.location_id) ? player_home_safe_position(_grid.location_id) : LOCATIONS[_grid.location_id].safe_position;
    if (_safe == undefined) { return { x: _x, y: _y }; }
    return is_array(_safe) ? { x: _safe[0], y: _safe[1] } : { x: _safe.x, y: _safe.y };
}

// Whether every part of a snapshot is here. One that lost a part is asked for again.
function mt_sync_pending_ready(_p) {
    if (_p[$ "world"] == undefined || _p[$ "need_terrain"] == undefined) { return false; }
    return !_p.need_terrain || _p.terrain != undefined;
}

function mt_sync_try_apply_pending() {
    var _s = mt_sync_state();
    var _p = _s.pending;
    if (!mt_sync_pending_ready(_p)) { return; }
    if (mt_dev_holds_apply()) { return; }
    // Not over the night summary. A player whose day ended on the farm is still
    // there while it shows: the new morning would come in under it, and its
    // button would lock for a night that is over. Its own new day comes first.
    if (!mt_is_host() && (ANCHOR.get_menu(Menu.Eod) != undefined || mt_night_state().due)) { return; }
    // Not in the middle of a room change, cutscene or menu-less pause.
    if (!mt_in_world() || TAXI.itinerary != undefined) { return; }
    // Applying rebuilds the room: wait for a scene or an open chest to end.
    if (has_flag(PAUSE_STATUS, PauseStatus.CUTSCENE)) { return; }
    var _chest = ANCHOR.get_menu(Menu.Storage);
    if (_chest != undefined) {
        // Bounded like the other menus (X28): a chest left open must not keep
        // the farmhand in an old world for ever.
        _s.chest_wait = (_s[$ "chest_wait"] ?? 0) + 1;
        if (_s.chest_wait > 1800) { _s.chest_wait = 0; try { _chest.close(); } catch (_ec) {} }
        return;
    }
    _s.chest_wait = 0;
    // Any other open menu (a shop, a dialogue) also sets PAUSE_STATUS. Wait for
    // it, except when the open menu is one that the apply itself ends or must
    // not wait for: this mod's popups, character creation, the night summary.
    // Bounded, so a menu that never closes cannot hold the world back forever.
    if (PAUSE_STATUS != 0
        && ANCHOR.get_menu(Menu.Popup) == undefined
        && ANCHOR.get_menu(Menu.Customization) == undefined
        && ANCHOR.get_menu(Menu.Eod) == undefined) {
        _s.pause_wait = (_s[$ "pause_wait"] ?? 0) + 1;
        if (_s.pause_wait <= 1800) { return; }
    }
    _s.pause_wait = 0;

    // First the places are built beside the old world, over some frames.
    var _stage = _s[$ "stage"];
    if (_stage != undefined && (_stage.world != _p.world || _stage.cal != CALENDAR.time)) { mt_sync_stage_drop(); _stage = undefined; }
    if (_stage == undefined) {
        var _read = try_read_json_file(_p.world, undefined, false);
        var _terrain = undefined;
        try {
            if (_p.need_terrain && file_exists(_p.terrain)) { _terrain = buffer_load(_p.terrain); }
        } catch (_e) { _terrain = undefined; }
        _s.stage = { world: _p.world, cal: CALENDAR.time, snap: _read, buffer: _terrain, at: 0, longest: 0, frames: 0, grids: {}, chests: [], plants: [],
            forage: array_create(LocationId.LEN, undefined), digs: array_create(LocationId.LEN, undefined) };
        if (is_struct(_read) && is_array(_read[$ "locations"])) { return; }
        _stage = _s.stage;
    } else if (!mt_sync_stage_step(_stage, MT_STAGE_US)) { return; }
    var _snap = _stage.snap;
    var _buffer = _stage.buffer;
    _stage.buffer = undefined;      // deleted below
    mt_sync_drop_pending();
    if (!is_struct(_snap) || !is_array(_snap[$ "locations"])) {
        mt_warn("world snapshot was unreadable, asking again");
        _s.want_snapshot = true;
        _s.requested_frame = -100000;
        if (_buffer != undefined) { buffer_delete(_buffer); }
        return;
    }
    // A world from before the night this player just slept through: it came during a
    // scene that lasted the whole day (a wedding). Loading it would bring that day
    // back, scene and all. The host's morning is on its way. (Three times at most,
    // so a game that is a day ahead for another reason still gets the host's day.)
    if (_s.adopted && mt_night_state().morning != undefined && is_numeric(_snap[$ "cal"]) && _snap.cal < CALENDAR.time && (_s[$ "old_worlds"] ?? 0) < 3) {
        _s.old_worlds = (_s[$ "old_worlds"] ?? 0) + 1;
        if (_buffer != undefined) { buffer_delete(_buffer); }
        mt_log("left out a world of a day that is over");
        _s.want_snapshot = true;
        return;
    }
    _s.old_worlds = 0;
    var _before = _s.applied;
    var _snapno = _p[$ "snap"];
    try {
        mt_sync_apply_snapshot(_snap, _buffer, _stage);
        if (_s.applied != _before) {
            _s.want_snapshot = false;
            if (is_numeric(_snapno)) { _s.last_snap = _snapno; }
            // Ask for what changed while the snapshot was on its way (R2).
            if (is_numeric(_snap[$ "ws"])) { mt_send(MT_TO_HOST, { t: "wa", ws: _snap.ws }); }
            // The host's morning is in place: a gate left open by a night this
            // player did not sleep through must not let the next faint through
            // unheld and unreported.
            mt_night_state().gate_open = false;
        }
    } catch (_e2) {
        mt_warn("applying the world snapshot failed: " + string(_e2));
        mt_sync_apply_failed("the room you are in");
    }
    if (_buffer != undefined) { buffer_delete(_buffer); }
}

// ---------------------------------------------------------------------------
// Live changes: detection
// ---------------------------------------------------------------------------

function mt_sync_grid_ref(_grid) {
    if (_grid.location_id == LocationId.Dungeon) { return [_grid.location_id, -1, mt_mines_room()]; }
    return [_grid.location_id, _grid.dyn_index == undefined ? -1 : _grid.dyn_index];
}

// The snapshot a newcomer loads holds each hung date photo with the host's
// list index: send those objects again with their pictures (`dp`).
function mt_sync_send_photos(_to) {
    try {
        if (array_length(DATE_PHOTOS) == 0) { return; }
        var _spots = [LocationId.PlayerHome, LocationId.Farm];
        for (var _gi = 0; _gi < array_length(_spots); _gi++) {
        var _grid = GRIDS[_spots[_gi]];
        if (!mt_sync_grid_shared(_grid)) { continue; }
        var _w = _grid.dims.x;
        var _seen = {};
        for (var _ni = 0; _ni < _w * _grid.dims.y; _ni++) {
            if (_grid.node_object_id[_ni] == undefined) { continue; }
            var _p = _grid.node_parent[_ni];
            if (!is_numeric(_p[$ "date_photo"])) { continue; }
            var _key = mt_sync_node_key(_p);
            if (_seen[$ _key] != undefined) { continue; }
            _seen[$ _key] = true;
            var _data = mt_sync_object_data(_p);
            if (_data[$ "dp"] == undefined) { continue; }
            mt_send(_to, { t: "wo", g: mt_sync_grid_ref(_grid), x: _p.top_left_x, y: _p.top_left_y, o: _data.o, iv: _data.iv, dp: _data.dp });
        }
        }
    } catch (_e) { mmapi_warn_rate_limited("mt_photo_join", MT_MOD, "could not send the hung date photos: " + string(_e)); }
}

function mt_sync_find_grid(_ref) {
    if (!is_array(_ref) || array_length(_ref) < 2) { return undefined; }
    var _loc = _ref[0];
    var _dyn = _ref[1];
    if (!is_numeric(_loc) || !is_numeric(_dyn)) { return undefined; }
    if (_dyn >= 0) {
        if (DYNAMIC_GRIDS == undefined || _dyn >= DYNAMIC_GRIDS.count()) { return undefined; }
        var _g = DYNAMIC_GRIDS.get(_dyn);
        return (_g != undefined && _g.location_id == _loc) ? _g : undefined;
    }
    if (_loc == LocationId.Dungeon) {
        var _fl = array_length(_ref) > 2 ? _ref[2] : undefined;
        return (mt_mines_here() && GRID != undefined && GRID.location_id == LocationId.Dungeon && mt_mines_room() == _fl) ? GRID : undefined;
    }
    if (_loc < 0 || _loc >= LocationId.LEN || GRIDS == undefined) { return undefined; }
    return GRIDS[_loc];
}

// Whether changes to this grid are shared at all.
function mt_sync_grid_shared(_grid) {
    return _grid != undefined && (_grid.location_id != LocationId.Dungeon || mt_mines_here()) && _grid.is_setup;
}

function mt_sync_baseline(_grid) {
    var _s = mt_sync_state();
    var _n = _grid.node_len;
    _s.grid = _grid;
    _s.oid = array_create(_n, undefined);
    _s.rx = array_create(_n, undefined);
    _s.ry = array_create(_n, undefined);
    _s.gk = array_create(_n, undefined);
    _s.wet = array_create(_n, false);
    array_copy(_s.oid, 0, _grid.node_object_id, 0, _n);
    var _ids = _grid.node_object_id;
    var _parents = _grid.node_parent;
    var _live = {};
    var _trees = {};    // object id -> is it a tree (asked once for each kind)
    for (var _i = 0; _i < _n; _i++) {
        if (_ids[_i] != undefined) {
            var _kind = string(_ids[_i]);
            if (_trees[$ _kind] == undefined) { _trees[$ _kind] = mt_sync_is_tree(_ids[_i]); }
            var _px = _parents[_i].top_left_x;
            var _py = _parents[_i].top_left_y;
            _s.rx[_i] = _px;
            _s.ry[_i] = _py;
            _live[$ mt_sync_root_key(_px, _py, _trees[$ _kind])] = _ids[_i];
        }
    }
    _s.live = _live;
    // The rug layer (paths, doormats, area rugs) is separate from the objects.
    _s.rid = array_create(_n, undefined);
    _s.rrx = array_create(_n, undefined);
    _s.rry = array_create(_n, undefined);
    _s.rlive = {};
    array_copy(_s.rid, 0, _grid.node_rug_id, 0, _n);
    for (var _r = 0; _r < _n; _r++) {
        if (_grid.node_rug_id[_r] != undefined) {
            var _rp = _grid.node_rug_parent[_r];
            _s.rrx[_r] = _rp.top_left_x;
            _s.rry[_r] = _rp.top_left_y;
            _s.rlive[$ (string(_rp.top_left_x) + ":" + string(_rp.top_left_y))] = _grid.node_rug_id[_r];
        }
    }
    array_copy(_s.gk, 0, _grid.node_terrain_ground_kind, 0, _n);
    array_copy(_s.wet, 0, _grid.node_terrain_is_watered, 0, _n);
    _s.sigs = {};
    _s.sig_frame = {};
    _s.cursor = 0;
    _s.terrain_out = [];
}

// What a block of cells holds right now, taken before somebody else's change
// is applied to it. undefined when that grid is not the one being scanned.
function mt_sync_capture_rect(_grid, _x0, _y0, _x1, _y1) {
    var _s = mt_sync_state();
    if (_s.grid != _grid) { return undefined; }
    var _w = _grid.dims.x;
    _x0 = max(0, _x0);
    _y0 = max(0, _y0);
    _x1 = min(_w - 1, _x1);
    _y1 = min(_grid.dims.y - 1, _y1);
    var _cells = [];
    for (var _yy = _y0; _yy <= _y1; _yy++) {
        for (var _xx = _x0; _xx <= _x1; _xx++) {
            var _ni = _yy * _w + _xx;
            var _o = _grid.node_object_id[_ni];
            array_push(_cells, [_ni, _o,
                _o == undefined ? undefined : _grid.node_parent[_ni].top_left_x,
                _o == undefined ? undefined : _grid.node_parent[_ni].top_left_y,
                _grid.node_terrain_ground_kind[_ni], _grid.node_terrain_is_watered[_ni]]);
        }
    }
    return _cells;
}

// Put what applying that change altered into the private copy, so it is not
// reported back as a local one. Only that: a change this player made nearby
// that the scan has not reached yet must stay different, or it is never sent.
function mt_sync_rebaseline_changed(_grid, _before) {
    var _s = mt_sync_state();
    if (_before == undefined || _s.grid != _grid) { return; }
    for (var _i = 0; _i < array_length(_before); _i++) {
        var _b = _before[_i];
        var _ni = _b[0];
        var _o = _grid.node_object_id[_ni];
        var _rx = _o == undefined ? undefined : _grid.node_parent[_ni].top_left_x;
        var _ry = _o == undefined ? undefined : _grid.node_parent[_ni].top_left_y;
        if (_o != _b[1] || _rx != _b[2] || _ry != _b[3]) {
            _s.oid[_ni] = _o;
            _s.rx[_ni] = _rx;
            _s.ry[_ni] = _ry;
        }
        if (_grid.node_terrain_ground_kind[_ni] != _b[4]) { _s.gk[_ni] = _grid.node_terrain_ground_kind[_ni]; }
        if (_grid.node_terrain_is_watered[_ni] != _b[5]) { _s.wet[_ni] = _grid.node_terrain_is_watered[_ni]; }
    }
}

function mt_sync_object_synced(_oid) {
    // Buildings carry whole interiors and are placed overnight: they travel
    // with the morning snapshot instead.
    // Secret area chests are each player's own: the game refills them from
    // the player's own count, so an opened one is never sent (TODO.md).
    if (_oid == ObjectId.TreasureChestSecret) { return false; }
    return object_id_to_object_category(_oid) != ObjectCategory.Building;
}

// A building's removal is sent, though the building itself is not: the host's
// removal (the sign's "Remove building") would otherwise stay a building on
// every guest until the next snapshot, with its chests full (X54). Only the
// host's removal is ever applied (mt_sync_apply_delete).
function mt_sync_object_removal_synced(_oid) {
    return mt_sync_object_synced(_oid) || object_id_to_object_category(_oid) == ObjectCategory.Building;
}

function mt_sync_object_data(_node) {
    var _invs = List();
    var _obj = create_grid_object_serialization_data(_node, _invs);
    var _data = { o: _obj, iv: _invs.to_array() };
    // Which quest a town box belongs to is each player's own (mt_items_quest_boxes).
    if (_node.object_id == ObjectId.TurnInBox && _obj[$ "quest_id"] != undefined) { _obj.quest_id = ""; }
    mt_sync_restore_unknown(_node, _data);
    // A hung date photo points into this game's own list of photos: send the
    // picture itself, the receiver finds or adds it and points at its own entry.
    try {
        var _dpi = _node[$ "date_photo"];
        if (is_numeric(_dpi) && _dpi >= 0 && _dpi < array_length(DATE_PHOTOS)) {
            var _ph = DATE_PHOTOS[_dpi];
            if (is_string(_ph.photo) && _ph.photo != "") {
                _data.dp = { photo: _ph.photo, npc: _ph.npc, timestamp: _ph.timestamp, date: _ph.date };
            }
        }
    } catch (_edp) { mmapi_warn_rate_limited("mt_photo_send", MT_MOD, "could not send a date photo: " + string(_edp)); }
    mt_photo_each_slot_item(_data.iv, mt_photo_pack_item);
    return _data;
}

// The receiving half: the object's `date_photo` becomes the index of the same
// picture in this game's list (added when it is not there yet).
function mt_photo_index(_dp) {
    if (!is_struct(_dp) || !is_string(_dp[$ "photo"]) || _dp.photo == "") { return undefined; }
    for (var _i = 0; _i < array_length(DATE_PHOTOS); _i++) {
        if (DATE_PHOTOS[_i].photo == _dp.photo) { return _i; }
    }
    array_push(DATE_PHOTOS, { photo: _dp.photo, photo_decompressed: undefined, npc: _dp.npc, timestamp: _dp.timestamp, date: _dp.date });
    return array_length(DATE_PHOTOS) - 1;
}

function mt_sync_import_photo(_obj, _d) {
    try {
        var _idx = mt_photo_index(_d[$ "dp"]);
        if (_idx != undefined) { _obj.date_photo = _idx; }
    } catch (_e) { mmapi_warn_rate_limited("mt_photo_recv", MT_MOD, "could not take a date photo: " + string(_e)); }
}

// A date photo *item* (in a chest, on the ground) holds the same kind of index
// into its owner's list: the serialized item gets the picture (`dpp`) and the
// receiver points it at its own entry.
function mt_photo_pack_item(_s) {
    try {
        var _i = is_struct(_s) ? _s[$ "date_photo"] : undefined;
        if (is_numeric(_i) && _i >= 0 && _i < array_length(DATE_PHOTOS)) {
            var _ph = DATE_PHOTOS[_i];
            if (is_string(_ph.photo) && _ph.photo != "") { _s.dpp = { photo: _ph.photo, npc: _ph.npc, timestamp: _ph.timestamp, date: _ph.date }; }
        }
    } catch (_e) {}
}

function mt_photo_unpack_item(_s) {
    try {
        if (!is_struct(_s) || !is_struct(_s[$ "dpp"])) { return; }
        var _i = mt_photo_index(_s.dpp);
        if (_i != undefined) { _s.date_photo = _i; }
    } catch (_e) {}
}

// Every serialized item in an object's inventories (`iv`: arrays of slots).
function mt_photo_each_slot_item(_iv, _fn) {
    if (!is_array(_iv)) { return; }
    for (var _a = 0; _a < array_length(_iv); _a++) {
        var _inv = _iv[_a];
        if (!is_array(_inv)) { continue; }
        for (var _b = 0; _b < array_length(_inv); _b++) {
            var _slot = _inv[_b];
            if (is_struct(_slot) && is_struct(_slot[$ "item"])) { _fn(_slot.item); }
        }
    }
}

// Items from a mod this game lacks (decision 7, `mod_item_unknown`): the game
// loads an unknown item id as its placeholder, so a container sent on would
// lose the other player's item. The original entries are kept per object and
// slot when it is loaded, and put back where the placeholder is still in the
// same slot when the object is sent again.
function mt_sync_unknown_key(_x, _y) { return string(_x) + ":" + string(_y); }

function mt_sync_keep_unknown(_x, _y, _iv) {
    var _s = mt_sync_state();
    if (_s[$ "unknown"] == undefined) { _s.unknown = {}; }
    var _key = mt_sync_unknown_key(_x, _y);
    struct_remove(_s.unknown, _key);
    if (!is_array(_iv)) { return; }
    var _kept = [];
    var _any = false;
    for (var _i = 0; _i < array_length(_iv); _i++) {
        var _inv = _iv[_i];
        if (!is_array(_inv)) { continue; }
        for (var _j = 0; _j < array_length(_inv); _j++) {
            var _slot = _inv[_j];
            if (!is_struct(_slot) || !is_struct(_slot[$ "item"]) || !is_string(_slot.item[$ "item_id"])) { continue; }
            if (try_string_to_item_id(_slot.item.item_id) == undefined) {
                array_push(_kept, { i: _i, j: _j, item: json_parse(json_stringify(_slot.item)) });
                _any = true;
            }
        }
    }
    if (_any) { _s.unknown[$ _key] = _kept; }
}

function mt_sync_restore_unknown(_node, _data) {
    var _s = mt_sync_state();
    var _all = _s[$ "unknown"];
    if (_all == undefined) { return; }
    var _kept = _all[$ mt_sync_unknown_key(_node.top_left_x, _node.top_left_y)];
    if (_kept == undefined || !is_array(_data.iv)) { return; }
    var _placeholder = item_id_to_string(ItemId.UnknownItem);
    for (var _n = 0; _n < array_length(_kept); _n++) {
        var _i = _kept[_n].i;
        var _j = _kept[_n].j;
        if (_i >= array_length(_data.iv)) { continue; }
        var _inv = _data.iv[_i];
        if (is_struct(_inv)) { _inv = _inv.serialize(); _data.iv[_i] = _inv; }
        if (!is_array(_inv) || _j >= array_length(_inv)) { continue; }
        var _slot = _inv[_j];
        if (is_struct(_slot) && is_struct(_slot[$ "item"]) && _slot.item[$ "item_id"] == _placeholder) {
            _slot.item = json_parse(json_stringify(_kept[_n].item));
        }
    }
}

// `_data` and `_sig` may be given by a caller that has just serialized the same
// object (the signature sweep), so it is not done twice (X4).
function mt_sync_emit_object(_grid, _node, _rug = false, _data = undefined, _sig = undefined) {
    if (!mt_sync_object_synced(_node.object_id)) { return undefined; }
    var _s = mt_sync_state();
    if (_data == undefined) {
        try {
            _data = mt_sync_object_data(_node);
        } catch (_e) {
            mmapi_warn_rate_limited("mt_sync_ser", MT_MOD, "could not serialize an object: " + string(_e));
            return undefined;
        }
    }
    if (_sig == undefined) { _sig = json_stringify(_data); }
    var _msg = { t: "wo", g: mt_sync_grid_ref(_grid), x: _node.top_left_x, y: _node.top_left_y, o: _data.o, iv: _data.iv };
    if (_data[$ "dp"] != undefined) { _msg.dp = _data.dp; }
    if (_rug) { _msg.r = 1; }
    mt_sync_publish(_msg);
    _s.sent += 1;
    return _sig;
}

// Find a cell occupied by the object whose footprint starts at (_x, _y). The
// top-left cell itself is often empty (a tree only blocks its trunk).
// A tree leaves the corners of its 6x6 cells free, its own root among them: grass can
// grow there, and has the same root. So a tree has a name of its own.
function mt_sync_is_tree(_oid) {
    return _oid != undefined && object_id_to_object_category(_oid) == ObjectCategory.Tree;
}

function mt_sync_root_key(_x, _y, _tree) {
    return string(_x) + ":" + string(_y) + (_tree ? ":t" : "");
}

function mt_sync_node_key(_node) {
    return mt_sync_root_key(_node.top_left_x, _node.top_left_y, mt_sync_is_tree(_node.object_id));
}

// Is a change (`wo`, `wd`) about a tree?
function mt_sync_msg_tree(_d) {
    if (_d[$ "k"] == 1) { return true; }
    var _o = _d[$ "o"];
    return is_struct(_o) && is_string(_o[$ "object_id"]) && mt_sync_is_tree(try_string_to_object_id(_o.object_id));
}

// `_tree`: only a tree (true) or only something else (false); without it, whatever is first.
function mt_sync_find_by_root(_grid, _x, _y, _tree = undefined) {
    var _w = _grid.dims.x;
    var _x1 = min(_w - 1, _x + 12);
    var _y1 = min(_grid.dims.y - 1, _y + 12);
    for (var _yy = max(0, _y); _yy <= _y1; _yy++) {
        for (var _xx = max(0, _x); _xx <= _x1; _xx++) {
            var _ni = _yy * _w + _xx;
            if (_grid.node_object_id[_ni] == undefined) { continue; }
            var _p = _grid.node_parent[_ni];
            if (_p.top_left_x == _x && _p.top_left_y == _y && (_tree == undefined || mt_sync_is_tree(_p.object_id) == _tree)) { return _ni; }
        }
    }
    return undefined;
}

// The same for the rug layer: a rug that appears is sent as an object with
// `r: 1`, one that is gone as a removal with `r: 1` (X61).
function mt_sync_scan_rug(_s, _grid, _ni) {
    var _rid = _grid.node_rug_id[_ni];
    var _rrx = undefined;
    var _rry = undefined;
    if (_rid != undefined) {
        var _rp = _grid.node_rug_parent[_ni];
        _rrx = _rp.top_left_x;
        _rry = _rp.top_left_y;
    }
    var _old = _s.rid[_ni];
    if (_rid == _old && _rrx == _s.rrx[_ni] && _rry == _s.rry[_ni]) { return; }
    var _old_key = _old == undefined ? undefined : string(_s.rrx[_ni]) + ":" + string(_s.rry[_ni]);
    var _new_key = _rid == undefined ? undefined : string(_rrx) + ":" + string(_rry);
    var _old_x = _s.rrx[_ni];
    var _old_y = _s.rry[_ni];
    _s.rid[_ni] = _rid;
    _s.rrx[_ni] = _rrx;
    _s.rry[_ni] = _rry;
    if (_old_key != undefined && _old_key != _new_key && _s.rlive[$ _old_key] != undefined
        && mt_sync_find_rug_by_root(_grid, _old_x, _old_y) == undefined) {
        struct_remove(_s.rlive, _old_key);
        if (mt_sync_object_synced(_old)) {
            mt_sync_publish({ t: "wd", g: mt_sync_grid_ref(_grid), x: _old_x, y: _old_y, r: 1 });
            _s.sent += 1;
        }
    }
    if (_new_key != undefined && _s.rlive[$ _new_key] != _rid) {
        _s.rlive[$ _new_key] = _rid;
        mt_sync_emit_object(_grid, _grid.node_rug_parent[_ni], true);
    }
}

// The cells of the rug layer in a rectangle become the known state.
function mt_sync_rug_rebaseline(_grid, _x0, _y0, _x1, _y1) {
    var _s = mt_sync_state();
    if (_s.grid != _grid) { return; }
    var _w = _grid.dims.x;
    for (var _yy = max(0, _y0); _yy <= min(_grid.dims.y - 1, _y1); _yy++) {
        for (var _xx = max(0, _x0); _xx <= min(_w - 1, _x1); _xx++) {
            var _ni = _yy * _w + _xx;
            var _rid = _grid.node_rug_id[_ni];
            _s.rid[_ni] = _rid;
            if (_rid == undefined) {
                _s.rrx[_ni] = undefined;
                _s.rry[_ni] = undefined;
            } else {
                var _rp = _grid.node_rug_parent[_ni];
                _s.rrx[_ni] = _rp.top_left_x;
                _s.rry[_ni] = _rp.top_left_y;
                _s.rlive[$ (string(_rp.top_left_x) + ":" + string(_rp.top_left_y))] = _rid;
            }
        }
    }
}

// The rug whose footprint starts at (_x, _y), as a cell index.
function mt_sync_find_rug_by_root(_grid, _x, _y) {
    var _w = _grid.dims.x;
    var _x1 = min(_w - 1, _x + 12);
    var _y1 = min(_grid.dims.y - 1, _y + 12);
    for (var _yy = max(0, _y); _yy <= _y1; _yy++) {
        for (var _xx = max(0, _x); _xx <= _x1; _xx++) {
            var _ni = _yy * _w + _xx;
            if (_grid.node_rug_id[_ni] == undefined) { continue; }
            var _p = _grid.node_rug_parent[_ni];
            if (_p.top_left_x == _x && _p.top_left_y == _y) { return _ni; }
        }
    }
    return undefined;
}

// Compare one cell against the private copy and report what changed.
function mt_sync_scan_cell(_s, _grid, _ni, _xx, _yy) {
    var _oid = _grid.node_object_id[_ni];
    var _rx = undefined;
    var _ry = undefined;
    if (_oid != undefined) {
        // An object's identity is the top-left cell of its footprint.
        var _parent = _grid.node_parent[_ni];
        _rx = _parent.top_left_x;
        _ry = _parent.top_left_y;
    }
    var _old = _s.oid[_ni];
    if (_oid != _old || _rx != _s.rx[_ni] || _ry != _s.ry[_ni]) {
        var _old_key = _old == undefined ? undefined : mt_sync_root_key(_s.rx[_ni], _s.ry[_ni], mt_sync_is_tree(_old));
        var _new_key = _oid == undefined ? undefined : mt_sync_root_key(_rx, _ry, mt_sync_is_tree(_oid));
        var _old_x = _s.rx[_ni];
        var _old_y = _s.ry[_ni];
        _s.oid[_ni] = _oid;
        _s.rx[_ni] = _rx;
        _s.ry[_ni] = _ry;
        // Objects never shrink: a cell that stopped belonging to one means
        // the whole object is gone. `live` makes sure it is reported once.
        // Not when another one stands at the same root now (a smaller one in its place):
        // that one is told as itself, and this would take it away again.
        if (_old_key != undefined && _old_key != _new_key && _s.live[$ _old_key] != undefined
            && mt_sync_find_by_root(_grid, _old_x, _old_y, mt_sync_is_tree(_old)) == undefined) {
            var _held = _s.sigs[$ _old_key];
            struct_remove(_s.live, _old_key);
            struct_remove(_s.sigs, _old_key);
            if (mt_sync_object_removal_synced(_old) && (mt_is_host() || mt_sync_object_synced(_old))) {
                var _gone = { t: "wd", g: mt_sync_grid_ref(_grid), x: _old_x, y: _old_y };
                if (mt_sync_is_tree(_old)) { _gone.k = 1; }
                // What fell out of a chest, for a player who has it open (mt_items_rescue).
                else if (_held != undefined && object_id_to_object_category(_old) == ObjectCategory.Furniture) {
                    var _iv = json_parse(_held)[$ "iv"];
                    if (is_array(_iv) && array_length(_iv) == 1) { _gone.iv = _iv; }
                }
                mt_sync_publish(_gone);
                _s.sent += 1;
            }
        }
        if (_new_key != undefined && _s.live[$ _new_key] != _oid) {
            // A building where other objects stood (a finished construction
            // site): buildings are not sent as changes, so everybody gets a
            // fresh snapshot with it and its interior, a second later (X55).
            if (mt_is_host() && _old != undefined && !mt_sync_object_synced(_oid) && mt_sync_object_synced(_old)) {
                _s.send_all_at = __mt_rt().frame + 60;
            }
            _s.live[$ _new_key] = _oid;
            var _sig = mt_sync_emit_object(_grid, _grid.node_parent[_ni]);
            if (_sig != undefined) {
                _s.sigs[$ _new_key] = _sig;
                _s.sig_frame[$ _new_key] = __mt_rt().frame;
                mt_sync_far_update(_s, _grid, _grid.node_parent[_ni], _sig);
            }
        }
    }
    // Nearly every cell has no rug: look before calling, 600 times a frame.
    if (_grid.node_rug_id[_ni] != undefined || _s.rid[_ni] != undefined) { mt_sync_scan_rug(_s, _grid, _ni); }
    // Soil lives on a 2x2 lattice; the even cell speaks for its block.
    if ((_xx & 1) == 0 && (_yy & 1) == 0) {
        var _gk = _grid.node_terrain_ground_kind[_ni];
        var _wet = _grid.node_terrain_is_watered[_ni];
        if (_gk != _s.gk[_ni] || _wet != _s.wet[_ni]) {
            _s.gk[_ni] = _gk;
            _s.wet[_ni] = _wet;
            array_push(_s.terrain_out, [_xx, _yy, _gk == undefined ? -1 : _gk, _wet ? 1 : 0]);
        }
    }
}

// Objects next to the player can change without moving (a tree losing
// hit points, a chest gaining items): compare their serialized form.
function mt_sync_scan_signatures(_s, _grid, _cx, _cy, _radius, _from_y, _to_y) {
    var _frame = __mt_rt().frame;
    var _w = _grid.dims.x;
    var _x0 = max(0, _cx - _radius);
    var _y0 = max(0, _cy - _radius, _from_y);
    var _x1 = min(_w - 1, _cx + _radius);
    var _y1 = min(_grid.dims.y - 1, _cy + _radius, _to_y);
    var _seen = {};
    for (var _yy = _y0; _yy <= _y1; _yy++) {
        for (var _xx = _x0; _xx <= _x1; _xx++) {
            var _ni = _yy * _w + _xx;
            var _oid = _grid.node_object_id[_ni];
            if (_oid == undefined) { continue; }
            var _p = _grid.node_parent[_ni];
            var _key = mt_sync_node_key(_p);
            if (_seen[$ _key] != undefined) { continue; }
            _seen[$ _key] = true;
            if (!mt_sync_object_synced(_oid)) { continue; }
            mt_sync_check_signature(_s, _grid, _p, _key, _frame);
        }
    }
}

// Compare one object with its last reported state and report a change.
function mt_sync_check_signature(_s, _grid, _p, _key, _frame) {
    var _sig = undefined;
    var _data = undefined;
    try { _data = mt_sync_object_data(_p); _sig = json_stringify(_data); } catch (_e) { return; }
    var _known = _s.sigs[$ _key];
    if (_known == undefined) {
        _s.sigs[$ _key] = _sig;
        mt_sync_far_update(_s, _grid, _p, _sig);
    } else if (_known != _sig) {
        // At most two reports a second for any one object, in case
        // something in it ticks every frame.
        var _last = _s.sig_frame[$ _key];
        if (_last != undefined && _frame - _last < 30) { return; }
        _s.sig_frame[$ _key] = _frame;
        _s.sigs[$ _key] = mt_sync_emit_object(_grid, _p, false, _data, _sig) ?? _sig;
        mt_sync_far_update(_s, _grid, _p, _s.sigs[$ _key]);
    }
}

// A chest changed while standing in its room: what is remembered of it for when
// the player is elsewhere follows, or it would be sent again from there, over
// what another player is doing in it by then.
function mt_sync_far_update(_s, _grid, _node, _sig) {
    var _far = _s[$ "far_sigs"];
    if (_far == undefined || _node[$ "inventory"] == undefined) { return; }
    var _fk = mt_sync_far_key(_grid, _node);
    if (_far[$ _fk] != undefined) { _far[$ _fk] = _sig; }
}

// Chests and the shipping bin can change while nobody stands next to them
// (someone else is emptying them): check one storage object per call, wherever
// it is in the grid we are in.
function mt_sync_scan_storage(_s, _grid) {
    var _n = STORAGE_NODES.count();
    if (_n == 0) { return; }
    _s.stor_cursor = (_s.stor_cursor + 1) % _n;
    var _node = mt_sync_room_node(STORAGE_NODES.get(_s.stor_cursor));
    if (!mt_sync_object_synced(_node.object_id)) { return; }
    var _x = _node.top_left_x;
    var _y = _node.top_left_y;
    if (mt_sync_node_in_grid(_grid, _node)) {
        mt_sync_check_signature(_s, _grid, _node, string(_x) + ":" + string(_y), __mt_rt().frame);
        return;
    }
    // A chest in another room (crafting spends from every chest): watched by
    // the grid it stands in, with signatures that outlive room changes (X59).
    var _grids = mt_sync_current_grids();
    for (var _i = 0; _i < array_length(_grids); _i++) {
        var _g = _grids[_i];
        if (_g == _grid || !mt_sync_grid_shared(_g) || !mt_sync_node_in_grid(_g, _node)) { continue; }
        mt_sync_check_far_signature(_s, _g, _node);
        return;
    }
}

// Remember what is in every chest not looked at yet: a change can only be told
// against a known state, and one made in the first seconds after somebody joined
// (or the player changed rooms) would otherwise pass as that state.
function mt_sync_prime_storage(_s, _grid) {
    var _n = STORAGE_NODES.count();
    var _first = array_length(struct_get_names(_s[$ "far_sigs"] ?? {})) == 0;
    var _grids = _first ? mt_sync_current_grids() : [];
    for (var _i = 0; _i < _n; _i++) {
        var _node = mt_sync_room_node(STORAGE_NODES.get(_i));
        if (!mt_sync_object_synced(_node.object_id)) { continue; }
        if (mt_sync_node_in_grid(_grid, _node)) {
            var _key = string(_node.top_left_x) + ":" + string(_node.top_left_y);
            if (_s.sigs[$ _key] != undefined) { continue; }
            // Known from before, also while the player was elsewhere: reading every
            // chest again cost several frames on a big farm. What changed since is
            // found by the chest scan, one after the other.
            var _fk = mt_sync_far_key(_grid, _node);
            if (_s[$ "far_sigs"] == undefined) { _s.far_sigs = {}; }
            if (_s.far_sigs[$ _fk] != undefined) { _s.sigs[$ _key] = _s.far_sigs[$ _fk]; continue; }
            mt_sync_check_signature(_s, _grid, _node, _key, __mt_rt().frame);
            if (_s.sigs[$ _key] != undefined) { _s.far_sigs[$ _fk] = _s.sigs[$ _key]; }
            continue;
        }
        for (var _g = 0; _g < array_length(_grids); _g++) {
            if (_grids[_g] == _grid || !mt_sync_grid_shared(_grids[_g]) || !mt_sync_node_in_grid(_grids[_g], _node)) { continue; }
            mt_sync_check_far_signature(_s, _grids[_g], _node);
            break;
        }
    }
}

function mt_sync_far_key(_grid, _node) {
    return json_stringify(mt_sync_grid_ref(_grid)) + "@" + string(_node.top_left_x) + ":" + string(_node.top_left_y);
}

function mt_sync_check_far_signature(_s, _grid, _node) {
    var _far = _s[$ "far_sigs"];
    if (_far == undefined) { _far = {}; _s.far_sigs = _far; }
    var _sig = undefined;
    try { _sig = json_stringify(mt_sync_object_data(_node)); } catch (_e) { return; }
    var _key = mt_sync_far_key(_grid, _node);
    var _known = _far[$ _key];
    if (_known == undefined) { _far[$ _key] = _sig; return; }
    if (_known == _sig) { return; }
    var _frame = __mt_rt().frame;
    var _last = _s[$ "far_frame"] ?? -100000;
    if (_frame - _last < 30 && _frame - (_s[$ "crafted"] ?? -1000) >= 120) { return; }
    _s.far_frame = _frame;
    _far[$ _key] = mt_sync_emit_object(_grid, _node) ?? _sig;
}

// The player left this grid: tell what was not looked at yet (far cells are swept
// over most of a second), or it would never be told. Not after a night or a new
// world: what differs then is not this player's doing.
function mt_sync_scan_left(_s) {
    var _grid = _s.grid;
    if (_grid == undefined || _s.oid == undefined || array_length(_s.oid) != _grid.node_len) { return; }
    // A mine floor is built anew each time, and its reference is the current room's.
    if (_grid.location_id == LocationId.Dungeon || _s[$ "scan_cal"] != CALENDAR.time || mt_night_state().gate_open) { return; }
    var _live = false;
    var _grids = mt_sync_current_grids();
    for (var _i = 0; _i < array_length(_grids); _i++) { if (_grids[_i] == _grid) { _live = true; break; } }
    if (!_live) { return; }
    var _w = _grid.dims.x;
    for (var _ni = 0; _ni < _grid.node_len; _ni++) { mt_sync_scan_cell(_s, _grid, _ni, _ni % _w, _ni div _w); }
    mt_sync_flush_terrain(_s, _grid);
}

function mt_sync_flush_terrain(_s, _grid) {
    while (array_length(_s.terrain_out) > 0) {
        var _take = min(MT_SYNC_TERRAIN_BATCH, array_length(_s.terrain_out));
        var _cells = [];
        array_copy(_cells, 0, _s.terrain_out, 0, _take);
        array_delete(_s.terrain_out, 0, _take);
        mt_sync_publish({ t: "wt", g: mt_sync_grid_ref(_grid), c: _cells });
        _s.sent += 1;
    }
}

function mt_sync_scan() {
    var _rt = __mt_rt();
    var _s = mt_sync_state();
    var _grid = GRID;
    if (_s.grid != undefined && _s.grid != _grid) {
        var _tl = get_timer();
        try { mt_sync_scan_left(_s); }
        catch (_el) { mmapi_warn_rate_limited("mt_sync_left", MT_MOD, "could not tell the last changes in a room: " + string(_el)); }
        _s.grid = undefined;
        _s.left_us = get_timer() - _tl;
    }
    if (!mt_sync_grid_shared(_grid)) {
        _s.grid = undefined;
        return;
    }
    if (_s.grid != _grid || _s.oid == undefined || array_length(_s.oid) != _grid.node_len) {
        var _t0 = get_timer();
        mt_sync_baseline(_grid);
        mt_sync_prime_storage(_s, _grid);
        _s.scan_cal = CALENDAR.time;
        _s.enter_us = get_timer() - _t0;
        return;
    }
    var _started = get_timer();
    var _w = _grid.dims.x;
    var _h = _grid.dims.y;

    if (_rt.frame % MT_SYNC_NEAR_INTERVAL == 0) {
        var _cx = floor(obj_ari.x / MT_CELL);
        var _cy = floor(obj_ari.y / MT_CELL);
        var _x0 = max(0, _cx - MT_SYNC_NEAR_RADIUS);
        var _y0 = max(0, _cy - MT_SYNC_NEAR_RADIUS);
        var _x1 = min(_w - 1, _cx + MT_SYNC_NEAR_RADIUS);
        var _y1 = min(_h - 1, _cy + MT_SYNC_NEAR_RADIUS);
        for (var _yy = _y0; _yy <= _y1; _yy++) {
            var _row = _yy * _w;
            for (var _xx = _x0; _xx <= _x1; _xx++) {
                mt_sync_scan_cell(_s, _grid, _row + _xx, _xx, _yy);
            }
        }
        // What is within the player's reach is looked at every time: that is
        // what they hit, load or harvest.
        mt_sync_scan_signatures(_s, _grid, _cx, _cy, MT_SYNC_REACH_RADIUS, _cy - MT_SYNC_REACH_RADIUS, _cy + MT_SYNC_REACH_RADIUS);
        // The rest a few rows at a time, not all in one frame.
        var _rows = ceil((2 * MT_SYNC_NEAR_RADIUS + 1) / MT_SYNC_SIG_INTERVAL);
        var _from = _cy - MT_SYNC_NEAR_RADIUS + ((_rt.frame div MT_SYNC_NEAR_INTERVAL) % MT_SYNC_SIG_INTERVAL) * _rows;
        mt_sync_scan_signatures(_s, _grid, _cx, _cy, MT_SYNC_NEAR_RADIUS, _from, _from + _rows - 1);
    } else {
        // What the player can reach is looked at every frame, so that what they
        // place or take away is sent at once.
        var _px = floor(obj_ari.x / MT_CELL);
        var _py = floor(obj_ari.y / MT_CELL);
        for (var _ry = max(0, _py - MT_SYNC_REACH_RADIUS); _ry <= min(_h - 1, _py + MT_SYNC_REACH_RADIUS); _ry++) {
            for (var _rx = max(0, _px - MT_SYNC_REACH_RADIUS); _rx <= min(_w - 1, _px + MT_SYNC_REACH_RADIUS); _rx++) {
                mt_sync_scan_cell(_s, _grid, _ry * _w + _rx, _rx, _ry);
            }
        }
        // Crafting spends from every chest at once: told before somebody else opens one.
        if (ANCHOR.get_menu(Menu.Crafting) != undefined) { _s.crafted = _rt.frame; }
        if (_rt.frame - (_s[$ "crafted"] ?? -1000) < 120) { repeat (3) { mt_sync_scan_storage(_s, _grid); } }
        else if (_rt.frame % 5 == 1) { mt_sync_scan_storage(_s, _grid); }
        var _n = _grid.node_len;
        var _count = min(MT_SYNC_SWEEP_CELLS, _n);
        var _ni = _s.cursor;
        for (var _k = 0; _k < _count; _k++) {
            if (_ni >= _n) { _ni = 0; }
            mt_sync_scan_cell(_s, _grid, _ni, _ni % _w, _ni div _w);
            _ni += 1;
        }
        _s.cursor = _ni;
    }

    mt_sync_flush_terrain(_s, _grid);
    _s.scan_cal = CALENDAR.time;
    var _scan_us = get_timer() - _started;
    _s.scan_us = _s.scan_us * 0.95 + _scan_us * 0.05;
    _s.scan_worst_us = max(_s[$ "scan_worst_us"] ?? 0, _scan_us);
}

// ---------------------------------------------------------------------------
// Live changes: applying what others did
// ---------------------------------------------------------------------------

// The game's erase empties a storage node onto the floor. A remote update or
// removal already carries what the object holds, so empty it first and the
// erase drops nothing (X57).
function mt_sync_drain_storage(_node) {
    if (!is_struct(_node)) { return; }
    // A chest standing on a table goes with the table.
    var _child = _node[$ "child_grid"];
    if (_child != undefined) {
        for (var _c = 0; _c < _child.node_len; _c++) {
            if (_child.node_object_id[_c] != undefined) { mt_sync_drain_storage(_child.node_parent[_c]); }
        }
    }
    var _inv = _node[$ "inventory"];
    if (_inv == undefined) { return; }
    try {
        for (var _i = 0; _i < _inv.size(); _i++) { _inv.slot(_i).drain(); }
    } catch (_e) {
        mmapi_warn_rate_limited("mt_sync_drain", MT_MOD, "could not empty a storage object: " + string(_e));
    }
}

// Two interiors of one kind (two small coops) share a location id, and the game
// takes a grid with the current room's id for the current room: writing to the
// other one draws a phantom in this room and breaks the erase (X62). Such a
// change waits until the player has left.
function mt_sync_twin_room(_grid) {
    return _grid != GRID && GRID != undefined && _grid.location_id == GRID.location_id;
}

function mt_sync_defer(_t, _d) {
    var _s = mt_sync_state();
    var _list = _s[$ "retry"] ?? [];
    var _key = mt_sync_retry_key(_d);
    for (var _i = array_length(_list) - 1; _i >= 0; _i--) {
        if (_list[_i].key == _key) { array_delete(_list, _i, 1); }
    }
    if (array_length(_list) < 1024) { array_push(_list, { key: _key, t: _t, d: _d, left: 1800, defer: true }); }
    _s.retry = _list;
}

// A mine's treasure chest that somebody opened is opened here in place: put
// there anew it would be drawn closed, and an enemy floor's reward chest is held
// by the game's own scene. That one, while locked, is each player's own.
// Returns whether the change is dealt with.
function mt_sync_open_chest(_grid, _ni, _oid) {
    var _node = _grid.node_parent[_ni];
    if (_grid.location_id != LocationId.Dungeon || _node.object_id != _oid || _node.prototype[$ "chest"] == undefined) { return false; }
    if (_node[$ "is_locked"] == true || _node[$ "is_open"] == true) { return true; }
    _node.is_open = true;
    mt_sync_draw_chest_open(_node);
    try { mt_sync_state().sigs[$ (string(_node.top_left_x) + ":" + string(_node.top_left_y))] = json_stringify(mt_sync_object_data(_node)); } catch (_e) {}
    return true;
}

// The reward chest of the fight on this floor: the game's own scenes hold on to that
// very object, so it is never replaced or removed from outside.
function mt_sync_own_arena_chest(_grid, _ni) {
    if (_grid.location_id != LocationId.Dungeon) { return false; }
    var _node = _grid.node_parent[_ni];
    if (_node.prototype[$ "chest"] == undefined) { return false; }
    if (_node[$ "is_locked"] == true) { return true; }
    return _grid == GRID && instance_exists(obj_dungeon_ladder_down) && obj_dungeon_ladder_down.linked_chest == _node;
}

function mt_sync_draw_chest_open(_node) {
    if (_node[$ "renderer"] == undefined || !instance_exists(_node.renderer)) { return; }
    _node.renderer.set_sprite(_node.prototype.chest.open_sprite);
    _node.renderer.image_speed = 0;
}

// Take everybody who blocks a placement out of the room for one moment.
function mt_sync_step_aside() {
    var _list = [];
    var _who = [obj_ari, obj_player_animal, obj_pet, par_NPC];
    for (var _i = 0; _i < array_length(_who); _i++) {
        with (_who[_i]) { array_push(_list, { i: id, x: x }); x = -100000; }
    }
    return _list;
}

function mt_sync_step_back(_list) {
    for (var _i = 0; _i < array_length(_list); _i++) {
        if (instance_exists(_list[_i].i)) { _list[_i].i.x = _list[_i].x; }
    }
}

// The game draws a table when it is placed, before the things on it are loaded: they
// were there but could not be seen or used until the room was entered again.
function mt_sync_draw_on_table(_x, _y) {
    var _ni = mt_sync_find_by_root(GRID, _x, _y);
    var _on = _ni == undefined ? undefined : GRID.node_parent[_ni][$ "child_grid"];
    if (_on == undefined) { return; }
    for (var _i = 0; _i < _on.node_len; _i++) {
        if (_on.node_object_id[_i] == undefined || _on.node_parent[_i][$ "renderer"] != undefined) { continue; }
        _on.initialize_node_renderer(_on.node_parent[_i]);
    }
}

function mt_sync_apply_object(_d) {
    var _grid = mt_sync_find_grid(_d[$ "g"]);
    var _obj = _d[$ "o"];
    if (_grid == undefined || !is_struct(_obj) || !is_numeric(_d[$ "x"]) || !is_numeric(_d[$ "y"])) { return; }
    if (mt_sync_twin_room(_grid)) { mt_sync_defer("wo", _d); return; }
    if (_grid.try_node_index_for_cell(_d.x, _d.y) == undefined) { return; }
    var _oid = try_string_to_object_id(_obj[$ "object_id"]);
    if (_oid == undefined || !mt_sync_object_synced(_oid)) { return; }
    if (_d[$ "r"] == 1) {
        // A rug or path lives in its own layer (X61).
        var _old_rug = mt_sync_find_rug_by_root(_grid, _d.x, _d.y);
        if (_old_rug != undefined) { erase_rug_node(_grid, _old_rug); }
        _grid.load_objects([json_parse(json_stringify(_obj))], mt_sync_inventories(_d[$ "iv"]));
        mt_sync_rug_rebaseline(_grid, _d.x - 1, _d.y - 1, _d.x + 12, _d.y + 12);
        return;
    }
    // An older version of the same object makes way for the incoming one.
    var _tree = mt_sync_is_tree(_oid);
    var _existing = mt_sync_find_by_root(_grid, _d.x, _d.y, _tree);
    if (_existing != undefined && _obj[$ "is_open"] == true && mt_sync_open_chest(_grid, _existing, _oid)) { return; }
    if (_existing != undefined && mt_sync_own_arena_chest(_grid, _existing)) {
        // A blow that landed on it: only the number.
        var _arena = _grid.node_parent[_existing];
        if (is_numeric(_obj[$ "hitpoints"])) { _arena.hitpoints = _obj.hitpoints; }
        try { mt_sync_state().sigs[$ (string(_d.x) + ":" + string(_d.y))] = json_stringify(mt_sync_object_data(_arena)); } catch (_ea) {}
        return;
    }
    var _before = mt_sync_capture_rect(_grid, _d.x - 1, _d.y - 1, _d.x + 12, _d.y + 12);
    var _open_inv = _existing == undefined ? undefined : mt_items_open_inventory(_grid.node_parent[_existing]);
    var _open_child = _existing == undefined ? undefined : mt_items_open_on_table(_grid.node_parent[_existing]);
    // The game places nothing where somebody stands. An object that was there already
    // changes under them all the same: it must not vanish until they step away.
    var _aside = _existing != undefined && _grid == GRID && _grid.node_object_id[_existing] == _oid ? mt_sync_step_aside() : [];
    if (_existing != undefined) {
        mt_sync_drain_storage(_grid.node_parent[_existing]);
        // Replaced, not broken: it must not count toward a mine floor's ladder.
        if (_grid.location_id == LocationId.Dungeon) { _grid.node_parent[_existing].ladder_candidate = false; }
        erase_object_node(_grid, _existing);
    }
    mt_sync_import_photo(_obj, _d);
    mt_photo_each_slot_item(_d[$ "iv"], mt_photo_unpack_item);
    try { mt_sync_keep_unknown(_d.x, _d.y, _d[$ "iv"]); } catch (_eu) { mmapi_warn_rate_limited("mt_unknown_items", MT_MOD, "could not keep unknown items: " + string(_eu)); }
    // A copy: the game writes live inventories into the things on a table, and this
    // message still goes to the other players, now or again later.
    try { _grid.load_objects([json_parse(json_stringify(_obj))], mt_sync_inventories(_d[$ "iv"])); }
    catch (_el) { mt_sync_step_back(_aside); throw _el; }
    mt_sync_step_back(_aside);
    if (_grid == GRID) { mt_sync_draw_on_table(_d.x, _d.y); }
    if (_oid == ObjectId.TurnInBox) { mt_items_quest_boxes(); }
    if (_open_inv != undefined) { mt_items_reattach(_grid, _d, _open_inv); }
    if (_open_child != undefined) { mt_items_reattach_on_table(_grid, _d, _open_child); }
    if (_obj[$ "is_open"] == true) {
        // The game draws it before it reads that it is open.
        var _oci = mt_sync_find_by_root(_grid, _d.x, _d.y);
        var _ocn = _oci == undefined ? undefined : _grid.node_parent[_oci];
        if (_ocn != undefined && _ocn.prototype[$ "chest"] != undefined) { mt_sync_draw_chest_open(_ocn); }
    }
    // A chest just replaced: the proposal guard must know its rings (1h).
    if (is_array(_d[$ "iv"]) && array_length(_d.iv) > 0) {
        try { mt_progress_ring_new(_grid, _d.x, _d.y); } catch (_er) { mmapi_warn_rate_limited("mt_rings", MT_MOD, "ring record failed: " + string(_er)); }
    }

    var _s = mt_sync_state();
    mt_sync_retry_note(_s, _grid, _d);
    if (_s.grid != _grid) { mt_sync_far_note(_s, _grid, _d); }
    if (_s.grid == _grid) {
        var _key = mt_sync_root_key(_d.x, _d.y, _tree);
        mt_sync_rebaseline_changed(_grid, _before);
        var _ni = mt_sync_find_by_root(_grid, _d.x, _d.y, _tree);
        if (_ni != undefined) {
            _s.live[$ _key] = _grid.node_object_id[_ni];
            try {
                _s.sigs[$ _key] = json_stringify(mt_sync_object_data(_grid.node_parent[_ni]));
                mt_sync_far_update(_s, _grid, _grid.node_parent[_ni], _s.sigs[$ _key]);
            } catch (_e) {}
        } else {
            struct_remove(_s.live, _key);
        }
    }
}

// The newest change this host's world holds with all before it: one still waiting
// to be placed (somebody stands there) is not in a snapshot yet, and is sent
// again after it.
function mt_sync_order_in_world(_s) {
    var _ws = _s.order;
    var _list = _s[$ "retry"] ?? [];
    for (var _i = 0; _i < array_length(_list); _i++) {
        var _n = _list[_i].d[$ "n"];
        if (is_numeric(_n)) { _ws = min(_ws, _n - 1); }
    }
    return _ws;
}

// An object the game refused to place (a player or an animal stands on the
// spot in this game) is tried again every second for a while (X56).
function mt_sync_retry_note(_s, _grid, _d) {
    var _list = _s[$ "retry"] ?? [];
    var _key = mt_sync_retry_key(_d);
    for (var _i = array_length(_list) - 1; _i >= 0; _i--) {
        if (_list[_i].key == _key) { array_delete(_list, _i, 1); }
    }
    if (mt_sync_find_by_root(_grid, _d.x, _d.y, mt_sync_msg_tree(_d)) == undefined && array_length(_list) < 64) {
        array_push(_list, { key: _key, t: "wo", d: _d, left: 1800 });
    }
    _s.retry = _list;
}

// Rugs and trees can share a root with something else.
function mt_sync_retry_key(_d) {
    return mt_sync_object_key(_d);
}

function mt_sync_retry_forget(_d) {
    var _s = mt_sync_state();
    var _list = _s[$ "retry"];
    if (_list == undefined) { return; }
    var _key = mt_sync_retry_key(_d);
    for (var _i = array_length(_list) - 1; _i >= 0; _i--) {
        if (_list[_i].key == _key) { array_delete(_list, _i, 1); }
    }
}

// An update for a room we are not in: remember it as the known state of that chest.
function mt_sync_far_note(_s, _grid, _d) {
    var _far = _s[$ "far_sigs"];
    if (_far == undefined) { return; }
    var _ni = mt_sync_find_by_root(_grid, _d.x, _d.y);
    if (_ni == undefined) { return; }
    var _node = _grid.node_parent[_ni];
    try { _far[$ mt_sync_far_key(_grid, _node)] = json_stringify(mt_sync_object_data(_node)); } catch (_e) {}
}

// Six times a second, so that something put where a player stood appears as soon
// as they step away; a long list (a room that is not loaded) once a second.
function mt_sync_retry_tick(_s) {
    var _list = _s[$ "retry"];
    if (_list == undefined || array_length(_list) == 0) { return; }
    var _short = array_length(_list) <= 32;
    if (!_short && __mt_rt().frame % 60 != 7) { return; }
    var _now = _list;
    _s.retry = [];
    for (var _i = 0; _i < array_length(_now); _i++) {
        var _e = _now[_i];
        _e.left -= _short ? 1 / 6 : 1;    // in seconds
        if (_e.left < 0) { continue; }
        // Something stands at that root now (the player placed one of its own):
        // the refused change is not applied over it.
        if (!(_e[$ "defer"] ?? false) && _e.t == "wo") {
            var _rg = mt_sync_find_grid(_e.d[$ "g"]);
            if (_rg != undefined && mt_sync_find_by_root(_rg, _e.d.x, _e.d.y, mt_sync_msg_tree(_e.d)) != undefined) { continue; }
        }
        // A newer change for the same object replaces this one.
        var _step = mt_sync_state();
        try {
            if (_e.t == "wd") { mt_sync_apply_delete(_e.d); } else { mt_sync_apply_object(_e.d); }
        } catch (_x) {}
        var _list2 = _step.retry;
        var _found = false;
        for (var _j = 0; _j < array_length(_list2); _j++) { if (_list2[_j].key == _e.key) { _list2[_j].left = _e.left; _found = true; } }
        if (_found) { continue; }
    }
}

function mt_sync_apply_delete(_d) {
    var _grid = mt_sync_find_grid(_d[$ "g"]);
    if (_grid == undefined || !is_numeric(_d[$ "x"]) || !is_numeric(_d[$ "y"])) { return; }
    if (mt_sync_twin_room(_grid)) { mt_sync_defer("wd", _d); return; }
    if (_d[$ "r"] == 1) {
        var _rn = mt_sync_find_rug_by_root(_grid, _d.x, _d.y);
        if (_rn != undefined) { erase_rug_node(_grid, _rn); }
        mt_sync_rug_rebaseline(_grid, _d.x - 1, _d.y - 1, _d.x + 12, _d.y + 12);
        return;
    }
    var _tree = mt_sync_msg_tree(_d);
    var _ni = mt_sync_find_by_root(_grid, _d.x, _d.y, _tree);
    if (_ni == undefined || !mt_sync_object_removal_synced(_grid.node_object_id[_ni])) { return; }
    if (mt_sync_own_arena_chest(_grid, _ni)) { return; }
    var _building = !mt_sync_object_synced(_grid.node_object_id[_ni]);
    // Buildings are the host's: a guest's removal is never applied (X54).
    if (_building && mt_is_host()) { return; }
    var _before = mt_sync_capture_rect(_grid, _d.x - 1, _d.y - 1, _d.x + 12, _d.y + 12);
    if (mt_items_close_gone(_grid.node_parent[_ni])) {
        try { mt_items_rescue(_grid.node_parent[_ni], _d[$ "iv"]); }
        catch (_er) { mmapi_warn_rate_limited("mt_items_rescue", MT_MOD, "could not save what was put into a broken chest: " + string(_er)); }
    }
    mt_sync_drain_storage(_grid.node_parent[_ni]);
    erase_object_node(_grid, _ni);
    if (_building) { global.__buildings = undefined; }
    var _s = mt_sync_state();
    if (_s.grid == _grid) {
        var _key = mt_sync_root_key(_d.x, _d.y, _tree);
        mt_sync_rebaseline_changed(_grid, _before);
        struct_remove(_s.live, _key);
        struct_remove(_s.sigs, _key);
    }
}

function mt_sync_apply_terrain(_d) {
    var _grid = mt_sync_find_grid(_d[$ "g"]);
    var _cells = _d[$ "c"];
    if (_grid == undefined || !is_array(_cells)) { return; }
    var _current = _grid == GRID;
    var _w = _grid.dims.x;
    for (var _i = 0; _i < array_length(_cells); _i++) {
        var _c = _cells[_i];
        if (!is_array(_c) || array_length(_c) < 4) { continue; }
        var _x = _c[0];
        var _y = _c[1];
        if (!is_numeric(_x) || !is_numeric(_y) || _x < 0 || _y < 0 || _x > _grid.dims.x - 2 || _y > _grid.dims.y - 2) { continue; }
        var _ni = _y * _w + _x;
        var _before = mt_sync_capture_rect(_grid, _x, _y, _x + 1, _y + 1);
        var _gk = _c[2];
        if (is_numeric(_gk) && _gk >= 0 && _grid.node_terrain_ground_kind[_ni] != _gk) {
            _grid.write_ground(_x, _y, _gk);
        }
        var _wet = _c[3] == 1;
        if (_grid.node_terrain_is_watered[_ni] != _wet) {
            _grid.node_terrain_is_watered[_ni] = _wet;
            _grid.node_terrain_is_watered[_ni + 1] = _wet;
            _grid.node_terrain_is_watered[_ni + _w] = _wet;
            _grid.node_terrain_is_watered[_ni + _w + 1] = _wet;
            if (_current && _grid.is_setup) { _grid.update_tilemap_for_node(_x, _y); }
        }
        mt_sync_rebaseline_changed(_grid, _before);
    }
}

// ---------------------------------------------------------------------------
// Live changes: the host's order
// ---------------------------------------------------------------------------

// Report a change made in this game.
function mt_sync_publish(_msg) {
    var _s = mt_sync_state();
    if (!mt_is_host()) {
        _msg.b = _s.seen;
        mt_send(MT_TO_HOST, _msg);
        return;
    }
    _s.order += 1;
    _msg.n = _s.order;
    mt_sync_remember(_s, _msg, __mt_rt().self_id);
    mt_send(MT_TO_ALL, _msg);
}

function mt_sync_object_key(_msg) {
    return (_msg[$ "r"] == 1 ? "r" : (mt_sync_msg_tree(_msg) ? "t" : "o")) + json_stringify(_msg[$ "g"]) + ":" + string(_msg[$ "x"]) + ":" + string(_msg[$ "y"]);
}

// The same with the grid reference already stringified (once per message).
function mt_sync_cell_key_s(_refkey, _cell) {
    return "c" + _refkey + ":" + string(_cell[0]) + ":" + string(_cell[1]);
}

function mt_sync_remember(_s, _msg, _by) {
    mt_mines_note_removed(_msg);
    if (_msg.t == "wt") {
        var _gk = json_stringify(_msg.g);
        for (var _i = 0; _i < array_length(_msg.c); _i++) {
            var _c = _msg.c[_i];
            _s.last[$ mt_sync_cell_key_s(_gk, _c)] = { n: _msg.n, by: _by, cell: _c, g: _msg.g };
        }
    } else {
        _s.last[$ mt_sync_object_key(_msg)] = { n: _msg.n, by: _by, msg: _msg };
    }
}

// Host: a guest applied a snapshot that held everything up to change `_ws`.
// Send it every newer change again, in order: the snapshot wiped those it had
// already applied (its own among them), or it had no world to apply them to.
function mt_sync_resend(_to, _ws) {
    var _s = mt_sync_state();
    var _keys = struct_get_names(_s.last);
    var _newer = [];
    for (var _i = 0; _i < array_length(_keys); _i++) {
        var _e = _s.last[$ _keys[_i]];
        if (_e.n > _ws) { array_push(_newer, _e); }
    }
    array_sort(_newer, function(_a, _b) { return _a.n - _b.n; });
    for (var _j = 0; _j < array_length(_newer); _j++) {
        var _c = _newer[_j];
        var _msg = _c[$ "msg"];
        // The dungeon is not part of a snapshot, so nothing there was wiped.
        var _ref = _msg != undefined ? _msg.g : _c.g;
        if (is_array(_ref) && _ref[0] == LocationId.Dungeon) { continue; }
        if (_msg != undefined) { mt_send(_to, _msg); continue; }
        // Soil cells of one grid that follow each other go out in batches.
        var _gk = json_stringify(_c.g);
        var _cells = [_c.cell];
        var _top = _c.n;
        while (_j + 1 < array_length(_newer) && array_length(_cells) < MT_SYNC_TERRAIN_BATCH) {
            var _nx = _newer[_j + 1];
            if (_nx[$ "msg"] != undefined || json_stringify(_nx.g) != _gk) { break; }
            array_push(_cells, _nx.cell);
            _top = _nx.n;
            _j += 1;
        }
        mt_send(_to, { t: "wt", g: _c.g, c: _cells, n: _top });
    }
    if (array_length(_newer) > 0) { mt_log("sent " + string(array_length(_newer)) + " change(s) made during a snapshot again"); }
}

// Was there a change by someone else that this sender had not seen?
function mt_sync_is_stale(_last, _by, _base) {
    return _last != undefined && _last.by != _by && _base < _last.n;
}

// Host: a guest's change to an object of the room this player is in. What the host's
// player did to it since the last scan is reported first, or the guest's would win
// over a tree that is already felled here.
function mt_sync_tell_own(_s, _d) {
    if (_s.grid == undefined || _s.grid != GRID || _s.oid == undefined || _d[$ "r"] == 1) { return; }
    if (!is_numeric(_d[$ "x"]) || !is_numeric(_d[$ "y"]) || mt_sync_find_grid(_d[$ "g"]) != GRID) { return; }
    var _w = GRID.dims.x;
    var _tree = mt_sync_msg_tree(_d);
    var _key = mt_sync_root_key(_d.x, _d.y, _tree);
    for (var _y = max(0, _d.y); _y <= min(GRID.dims.y - 1, _d.y + 6); _y++) {
        for (var _x = max(0, _d.x); _x <= min(_w - 1, _d.x + 6); _x++) {
            var _ni = _y * _w + _x;
            if (_s.rx[_ni] == _d.x && _s.ry[_ni] == _d.y) { mt_sync_scan_cell(_s, GRID, _ni, _x, _y); }
        }
    }
    var _at = mt_sync_find_by_root(GRID, _d.x, _d.y, _tree);
    if (_at == undefined || _s.sigs[$ _key] == undefined || !mt_sync_object_synced(GRID.node_object_id[_at])) { return; }
    if (struct_exists(_s.sig_frame, _key)) { struct_remove(_s.sig_frame, _key); }
    mt_sync_check_signature(_s, GRID, GRID.node_parent[_at], _key, __mt_rt().frame);
}

// Host: a guest's change arrives. Apply it and pass it on, or, where someone
// else got there first, send the guest what the host has.
function mt_sync_host_receive(_peer, _t, _d) {
    var _s = mt_sync_state();
    // From the announced night to the host's own new day this world is still
    // yesterday's: a change made now would be applied to the wrong day (V15).
    // The morning snapshot puts the sender right.
    if (mt_night_state().gate_open) { return; }
    var _base = is_numeric(_d[$ "b"]) ? _d.b : 0;
    var _msg = undefined;
    if (_t == "wt") {
        if (!is_array(_d[$ "c"])) { return; }
        var _ok = [];
        var _back = [];
        var _gk = json_stringify(_d[$ "g"]);
        for (var _i = 0; _i < array_length(_d.c); _i++) {
            var _c = _d.c[_i];
            if (!is_array(_c) || array_length(_c) < 4) { continue; }
            var _was = _s.last[$ mt_sync_cell_key_s(_gk, _c)];
            if (mt_sync_is_stale(_was, _peer.id, _base)) { array_push(_back, _was.cell); }
            else { array_push(_ok, _c); }
        }
        if (array_length(_back) > 0) { mt_send(_peer.id, { t: "wt", g: _d.g, c: _back, n: _s.order }); }
        if (array_length(_ok) == 0) { return; }
        _msg = { t: "wt", g: _d[$ "g"], c: _ok };
    } else {
        // What this player did to it a moment ago came first.
        try { mt_sync_tell_own(_s, _d); } catch (_eo) { mmapi_warn_rate_limited("mt_sync_own", MT_MOD, "could not send an own change first: " + string(_eo)); }
        var _last = _s.last[$ mt_sync_object_key(_d)];
        if (mt_sync_is_stale(_last, _peer.id, _base)) {
            mt_items_take_double(_peer.id, _d);
            mt_send(_peer.id, _last.msg);
            return;
        }
        _msg = { t: _t, g: _d[$ "g"], x: _d[$ "x"], y: _d[$ "y"] };
        if (_d[$ "r"] == 1) { _msg.r = 1; }
        if (_t == "wd" && _d[$ "k"] == 1) { _msg.k = 1; }
        if (_t == "wd" && is_array(_d[$ "iv"])) { _msg.iv = _d.iv; }
        if (_t == "wo") { _msg.o = _d[$ "o"]; _msg.iv = _d[$ "iv"]; if (_d[$ "dp"] != undefined) { _msg.dp = _d.dp; } }
    }
    _s.order += 1;
    _msg.n = _s.order;
    mt_sync_remember(_s, _msg, _peer.id);
    var _rt = __mt_rt();
    for (var _p = 0; _p < array_length(_rt.peer_ids); _p++) {
        if (_rt.peer_ids[_p] != _peer.id) { mt_send(_rt.peer_ids[_p], _msg); }
    }
    // With separate money the bin pays whoever filled it.
    var _bin = mt_money_is_bin(_t, _msg);
    if (_bin) { mt_money_bin_changed("host"); }
    mt_sync_apply_change(_t, _msg);
    if (_bin) { mt_money_bin_changed(mt_money_state().peer_fhid[$ string(_peer.id)] ?? "host"); }
}

function mt_sync_apply_change(_t, _d) {
    if (GRIDS == undefined) { return; }
    mt_sync_state().received += 1;
    try {
        if (_t == "wo") { mt_sync_apply_object(_d); }
        else if (_t == "wd") { mt_sync_retry_forget(_d); mt_sync_apply_delete(_d); }
        else { mt_sync_apply_terrain(_d); }
    } catch (_e) {
        mmapi_warn_rate_limited("mt_sync_apply", MT_MOD, "could not apply a world change (" + _t + "): " + string(_e));
    }
}

// A player left: forget when it was last sent a snapshot (X11).
function mt_sync_on_leave(_id) {
    var _s = mt_sync_state();
    var _sent = _s[$ "sent_at"];
    if (_sent != undefined && struct_exists(_sent, string(_id))) { struct_remove(_sent, string(_id)); }
}

// Host: remember when each peer was last sent a snapshot.
function mt_sync_note_sent(_to) {
    var _rt = __mt_rt();
    var _s = mt_sync_state();
    if (_s[$ "sent_at"] == undefined) { _s.sent_at = {}; }
    if (_to == MT_TO_ALL) {
        for (var _i = 0; _i < array_length(_rt.peer_ids); _i++) { _s.sent_at[$ string(_rt.peer_ids[_i])] = _rt.frame; }
    } else {
        _s.sent_at[$ string(_to)] = _rt.frame;
    }
}

function mt_sync_on_message(_peer, _t, _d) {
    var _rt = __mt_rt();
    var _s = mt_sync_state();
    switch (_t) {
        case "wreq":
            if (mt_is_host()) {
                // One snapshot in flight per peer: ignore a request while one is
                // queued, and one right after this peer was sent a snapshot
                // (the morning broadcast and the guest's own request cross).
                var _sent = _s[$ "sent_at"] ?? {};
                var _last = _sent[$ string(_peer.id)] ?? -100000;
                var _queued = false;
                for (var _q = 0; _q < array_length(_s.send_to); _q++) { if (_s.send_to[_q] == _peer.id) { _queued = true; } }
                if (!_queued && !mt_sync_job_for(_peer.id) && _rt.frame - _last > 300) { array_push(_s.send_to, _peer.id); }
            }
            break;
        case "wa":
            if (mt_is_host() && is_numeric(_d[$ "ws"])) { mt_sync_resend(_peer.id, _d.ws); }
            if (mt_is_host()) { mt_sync_send_photos(_peer.id); }
            // Bought while that world was on its way.
            if (mt_is_host()) { mt_send(_peer.id, { t: "hu", s: DECOR.size_upgrade, u: DECOR.upper_floor == true ? 1 : 0, v: DECOR.variant ?? -1 }); }
            if (mt_is_host() && _s[$ "animal_bases"] != undefined && _s.animal_bases.cal == CALENDAR.time) {
                var _base = _s.animal_bases.at[$ string(_d[$ "ws"])];
                if (_base != undefined) {
                    mt_ranch_catch_up(_peer.id, _base, _s.animal_bases.decor[$ string(_d.ws)]);
                    mt_progress_animals_catch_up(_peer.id, _base);
                    mt_ranch_trough_catch_up(_peer.id, _s.animal_bases.troughs[$ string(_d.ws)]);
                }
            }
            break;
        case "wo":
        case "wd":
        case "wt":
            if (mt_dev_holds_change(_peer, _t, _d)) { break; }
            if (mt_is_host()) {
                mt_sync_host_receive(_peer, _t, _d);
                break;
            }
            // Changes reach a guest through the host only.
            if (_peer.id != _rt.host_id) { break; }
            // Gone for the host, and broken here too without having been told yet: the
            // host takes back what fell out of it here (before its number is known).
            if (_t == "wd" && _s.adopted && _s.grid != undefined && _s.grid == GRID && is_numeric(_d[$ "x"]) && is_numeric(_d[$ "y"])
                && mt_sync_find_by_root(GRID, _d.x, _d.y, mt_sync_msg_tree(_d)) == undefined) {
                try { mt_sync_tell_own(_s, _d); } catch (_eo) { mmapi_warn_rate_limited("mt_sync_own", MT_MOD, "could not tell an own change first: " + string(_eo)); }
            }
            if (is_numeric(_d[$ "n"])) { _s.seen = max(_s.seen, _d.n); }
            // A guest that has not loaded the host's world yet has nothing
            // these changes could apply to.
            if (!_s.adopted) { break; }
            mt_sync_apply_change(_t, _d);
            break;
    }
}

// ---------------------------------------------------------------------------
// Per-frame work
// ---------------------------------------------------------------------------

// Host, per frame, also at its overnight summary (a player may join then): send the
// world to whoever needs it.
function mt_sync_send_tick(_summary = false) {
    var _rt = __mt_rt();
    var _s = mt_sync_state();
    // The morning's world goes out when the host stands in it.
    if (_summary && (_s.send_all || mt_night_state().gate_open)) { return; }
    if (_s.send_all && array_length(_rt.peer_ids) > 0) {
        _s.send_all = false;
        _s.send_to = [];
        mt_sync_note_sent(MT_TO_ALL);
        mt_sync_send_snapshot(MT_TO_ALL);
    } else if (_s[$ "job"] == undefined && array_length(_s.send_to) > 0 && !mt_night_state().gate_open) {
        // (Between the night and the host's morning there is only yesterday's world.)
        var _to = _s.send_to[0];
        array_delete(_s.send_to, 0, 1);
        if (mt_peer(_to) != undefined) { mt_sync_note_sent(_to); mt_sync_send_snapshot(_to); }
    }
    _s.send_all = false;
    try { mt_sync_job_step(); }
    catch (_ej) {
        // Not again every frame: whoever still needs a world asks for it.
        mt_sync_job_drop();
        _s.sent_at = {};
        mmapi_warn_rate_limited("mt_sync_job", MT_MOD, "could not build a world snapshot: " + string(_ej));
    }
    if (_s[$ "send_all_at"] != undefined && _rt.frame >= _s.send_all_at) {
        _s.send_all_at = undefined;
        _s.send_all = true;
    }
}

function mt_sync_tick() {
    var _rt = __mt_rt();
    var _s = mt_sync_state();

    if (mt_is_host()) {
        mt_sync_send_tick();
        // On a shared mine floor also alone: who comes later is told what is gone.
        if (array_length(_rt.peer_ids) > 0 || (GRID != undefined && GRID.location_id == LocationId.Dungeon && mt_mines_here())) {
            mt_sync_scan();
        } else if (_s.grid != undefined) {
            // Nobody to tell: whoever joins gets a snapshot, and the first scan
            // after that starts from what is there then.
            _s.grid = undefined;
            _s.far_sigs = {};
        }
        if (_rt.frame % 10 == 7) { mt_sync_retry_tick(_s); }
        return;
    }

    // First what is here already: every request costs the host a whole snapshot,
    // and the morning's is often waiting when this player wakes up.
    mt_sync_try_apply_pending();
    if (_s.want_snapshot && !(_s[$ "gave_up"] ?? false) && !mt_sync_pending_ready(_s.pending) && _rt.frame - _s.requested_frame > 600
        && _rt.frame - (_s[$ "coming_frame"] ?? -100000) > 600) {
        _s.requested_frame = _rt.frame;
        mt_send(MT_TO_HOST, { t: "wreq" });
    }
    // Between its own new day and the host's morning snapshot a guest stands in
    // a morning of its own simulating: nothing done there is the farm's (V15).
    if (_s.adopted && mt_night_state().morning == undefined) { mt_sync_scan(); }
    if (_s.adopted && _rt.frame % 10 == 7) { mt_sync_retry_tick(_s); }
}
