// Mistria Together - MtMines.gml: shared mine floors (experimental).
// SPDX-License-Identifier: GPL-3.0-or-later
//
// Behind a host setting. While on, players on the same floor share the layout
// (every game seeds the floor's generation from a session seed + the floor
// number) and the breakable objects on it. Monsters and their drops stay
// local. The game's own random numbers are restored right after the floor is
// built so play is not predictable.

function mt_mines_floor() {
    try { return DUNGEON_RUNNER.current_floor; } catch (_e) { return -1; }
}

// The room this player is in, as shared mines name it: the floor number, or
// the number negated for a treasure or ritual room that a player's perk put in
// place of that floor (`DungeonRunner.side_levels`). Two players on "floor 3"
// may stand in different rooms; changes only travel between the same one (TODO 1e).
function mt_mines_room() {
    var _f = mt_mines_floor();
    try {
        if (DUNGEON_RUNNER.current_level()[$ "is_side_room"] == true) { return -_f; }
    } catch (_e) {}
    return _f;
}

// The host's setting, as known on this machine.
function mt_mines_enabled() {
    var _rt = __mt_rt();
    if (!_rt.online || array_length(_rt.peer_ids) == 0) { return false; }
    return mt_world_state().mines;
}

// The game picks the dungeon's rooms (its itinerary) with random numbers that
// seeding does not control, so the host picks them once a day and sends the
// list. Rooms travel as text: their numeric ids are too big for JSON numbers.
function mt_mines_host_make() {
    // The host's switch, not mt_mines_enabled(): the switch is usually turned
    // on (or restored) before any guest is online, and the list must exist by
    // the time one joins (N4).
    if (!mt_is_host() || !mt_world_state().mines) { return; }
    mt_mines_state().removed = {};
    // A session's first day must not use the default seed: every session would
    // build the same object layout (X34).
    if (mt_world_state().mine_seed == 1) { mt_world_state().mine_seed = irandom(1000000000); }
    try {
        var _it = create_dungeon_itinerary(undefined);
        var _arr = [];
        for (var _i = 0; _i < _it.count(); _i++) {
            var _lv = _it.get(_i);
            array_push(_arr, { i: _lv.impl, r: string(_lv.gm_room), b: _lv.biome });
        }
        mt_world_state().mine_itin = _arr;
        mt_send(MT_TO_ALL, { t: "mi", l: _arr });
        mt_log("mines: made the day's itinerary (" + string(array_length(_arr)) + " floors)");
    } catch (_e) {
        mmapi_warn_rate_limited("mt_mines_make", MT_MOD, "could not make the mine itinerary: " + string(_e));
    }
}

// X41: the host keeps, per floor and day, the objects taken off it. A player
// who comes to a floor later asks for the list and removes them before play;
// changes are otherwise applied only to a floor someone stands on.
function mt_mines_note_removed(_msg) {
    if (!mt_is_host() || (_msg[$ "t"] != "wd" && _msg[$ "t"] != "wo") || _msg[$ "r"] == 1) { return; }
    var _g = _msg[$ "g"];
    if (!is_array(_g) || array_length(_g) < 3 || _g[0] != LocationId.Dungeon) { return; }
    var _m = mt_mines_state();
    var _k = string(_g[2]);
    if (_msg.t == "wo") {
        // Something stands at that root again: a late arrival must not erase it.
        var _list = _m.removed[$ _k];
        if (_list != undefined) {
            for (var _i = array_length(_list) - 1; _i >= 0; _i--) {
                if (_list[_i][0] == _msg.x && _list[_i][1] == _msg.y) { array_delete(_list, _i, 1); }
            }
        }
        return;
    }
    if (_m.removed[$ _k] == undefined) { _m.removed[$ _k] = []; }
    var _l = _m.removed[$ _k];
    if (array_length(_l) < 2000) { array_push(_l, [_msg.x, _msg.y]); }
    else { mmapi_warn_rate_limited("mt_mines_removed_cap", MT_MOD, "floor " + _k + ": more than 2000 removals; late arrivals will miss some"); }
}

function mt_mines_on_message(_peer, _t, _d) {
    var _m = mt_mines_state();
    if (_t == "mq" && mt_is_host() && is_numeric(_d[$ "f"])) {
        mt_send(_peer.id, { t: "mr", f: _d.f, l: _m.removed[$ string(_d.f)] ?? [] });
    }
    if (_t == "mr" && _peer.id == __mt_rt().host_id && is_numeric(_d[$ "f"]) && is_array(_d[$ "l"])) {
        array_push(_m.pending, { f: _d.f, l: _d.l, until: __mt_rt().frame + 600 });
    }
    if (_t == "mi" && _peer.id == __mt_rt().host_id && is_array(_d[$ "l"])) { mt_world_state().mine_itin = _d.l; }
}

function mt_mines_on_runner_created(_ctx) {
    var _w = mt_world_state();
    mt_log("mines: runner created, enabled=" + string(mt_mines_enabled()) + ", itinerary known=" + string(_w.mine_itin != undefined));
    if (!mt_mines_enabled() || _w.mine_itin == undefined) { return; }
    try {
        var _list = List();
        for (var _i = 0; _i < array_length(_w.mine_itin); _i++) {
            var _e = _w.mine_itin[_i];
            _list.push({ impl: _e.i, gm_room: int64(_e.r), biome: _e.b });
        }
        _ctx.runner.itinerary = _list;
        mt_log("mines: using the host's itinerary, " + string(array_length(_w.mine_itin)) + " rooms");
    } catch (_e2) {
        mmapi_warn_rate_limited("mt_mines_itinerary", MT_MOD, "could not use the host's mine rooms: " + string(_e2));
    }
}

function mt_mines_on_build_begin(_ctx) {
    if (!mt_mines_enabled()) { return; }
    var _floor = is_struct(_ctx) && is_numeric(_ctx[$ "floor"]) ? _ctx.floor : mt_mines_floor();
    random_set_seed(mt_world_state().mine_seed + _floor * 7919);
    var _ms = mt_mines_state();
    _ms.seeded = true;
    _ms.seeded_frame = __mt_rt().frame;
}

// If the floor-built event never follows a seeded build, do not leave the
// game's random numbers seeded: go back to real randomness after a while.
function mt_mines_tick() {
    var _m = mt_mines_state();
    if (array_length(_m.pending) > 0) { mt_mines_apply_pending(); }
    var _cs = _m[$ "chest_seed_until"];
    if (_cs != undefined) {
        var _written = false;
        try { _written = DUNGEON_RUNNER == undefined || DUNGEON_RUNNER.finished_enemy_floor != EnemyFloorState.None; } catch (_ew) { _written = true; }
        if (_written || __mt_rt().frame >= _cs) { _m.chest_seed_until = undefined; randomize(); }
    }
    if (_m.seeded && __mt_rt().frame - (_m[$ "seeded_frame"] ?? 0) > 60 * 20) {
        _m.seeded = false;
        randomize();
        mmapi_warn_rate_limited("mt_mines_seed", MT_MOD, "the mine floor was never reported built; random numbers released");
    }
}

function mt_mines_on_floor_built(_ctx) {
    var _m = mt_mines_state();
    if (mt_mines_enabled()) {
        var _f = mt_mines_room();
        if (mt_is_host()) { array_push(_m.pending, { f: _f, l: _m.removed[$ string(_f)] ?? [], until: __mt_rt().frame + 600 }); }
        else { mt_send(MT_TO_HOST, { t: "mq", f: _f }); }
    }
    if (!_m.seeded) { return; }
    _m.seeded = false;
    // An enemy floor writes its locked reward chest (`choose(gold, silver)`)
    // after the build: keep the random numbers seeded until it is written,
    // so both games pick the same chest. Released in mt_mines_tick.
    var _enemy = false;
    try { _enemy = mt_mines_enabled() && DUNGEON_RUNNER != undefined && DUNGEON_RUNNER.current_level().impl == DungeonImpl.Enemy; } catch (_ee) { _enemy = false; }
    if (_enemy) {
        random_set_seed(mt_world_state().mine_seed + mt_mines_floor() * 7919 + 1);
        _m.chest_seed_until = __mt_rt().frame + 180;
        return;
    }
    randomize();
}

// Remove what the host says is gone, once the floor is the current grid.
function mt_mines_apply_pending() {
    var _m = mt_mines_state();
    for (var _i = array_length(_m.pending) - 1; _i >= 0; _i--) {
        var _e = _m.pending[_i];
        var _ready = GRID != undefined && GRID.location_id == LocationId.Dungeon && GRID.is_setup && mt_mines_room() == _e.f;
        if (_ready) {
            for (var _j = 0; _j < array_length(_e.l); _j++) {
                var _c = _e.l[_j];
                if (is_array(_c) && array_length(_c) == 2) { mt_sync_apply_delete({ g: [LocationId.Dungeon, -1, _e.f], x: _c[0], y: _c[1] }); }
            }
            mt_log("mines: removed " + string(array_length(_e.l)) + " objects already gone on floor " + string(_e.f));
        }
        if (_ready || __mt_rt().frame > _e.until) { array_delete(_m.pending, _i, 1); }
    }
}

function mt_mines_state() {
    var _rt = __mt_rt();
    if (_rt[$ "mines"] == undefined) { _rt.mines = { seeded: false, removed: {}, pending: [] }; }
    return _rt.mines;
}

// Host: the setting and a fresh seed each morning.
function mt_mines_host_set(_on) {
    if (!mt_is_host()) { return; }
    var _w = mt_world_state();
    _w.mines = _on;
    mt_farm_state().mines_pref = _on;   // saved in the host tag, restored when hosting again
    _w.time_sent_frame = -100000;
    if (_on) { mt_mines_host_make(); }
}
