// Mistria Together - MtMines.gml: shared mine floors.
// SPDX-License-Identifier: GPL-3.0-or-later
//
// On unless the host's save says otherwise (`mines_own`). Players on the same floor share the layout
// (every game seeds the floor's generation from a session seed + the floor
// number) and the breakable objects on it. A monster's drops stay
// with who killed it. The game's own random numbers are restored right after the floor is
// built so play is not predictable.

function mt_mines_floor() {
    try { return DUNGEON_RUNNER.current_floor; } catch (_e) { return -1; }
}

// The room this player is in, as shared mines name it: the floor number, or a
// number below zero for a treasure or ritual room that a player's perk put in
// place of that floor (`DungeonRunner.side_levels`), made of the floor and the
// room. Two players on "floor 3" may stand in different rooms; changes only
// travel between the same one.
function mt_mines_room() {
    var _f = mt_mines_floor();
    try {
        var _lv = DUNGEON_RUNNER.current_level();
        if (_lv[$ "is_side_room"] == true) {
            // Its id is too long for a number that travels as JSON.
            var _id = string(_lv.gm_room);
            var _h = 0;
            for (var _i = 1; _i <= string_length(_id); _i++) { _h = (_h * 31 + ord(string_char_at(_id, _i))) mod 1000003; }
            return -(_h * 1000 + _f + 1);
        }
    } catch (_e) {}
    return _f;
}

// The host's setting, as known on this machine. A host alone builds and records
// the shared floors too: whoever joins later comes to the same ones.
function mt_mines_enabled() {
    var _rt = __mt_rt();
    if (!_rt.online || (array_length(_rt.peer_ids) == 0 && !mt_is_host())) { return false; }
    return mt_world_state().mines;
}

// Whether the floor this player is on is one of the day's shared ones. Not a
// trip begun with the game's own rooms (before joining, or before the switch
// was turned on): the same number is then another place, and stays private.
function mt_mines_here() {
    return mt_mines_enabled() && mt_mines_state()[$ "built_shared"] == true;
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
    mt_mines_state().dead = {};
    mt_mines_state().opened = {};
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
        mt_world_state().mine_look = mt_mines_own_look();
        mt_send(MT_TO_ALL, mt_mines_day_message());
        mt_log("mines: made the day's itinerary (" + string(array_length(_arr)) + " floors)");
    } catch (_e) {
        mmapi_warn_rate_limited("mt_mines_make", MT_MOD, "could not make the mine itinerary: " + string(_e));
    }
}

// The floor builder reads three things of the player whose game it runs in: the
// Treasured perk (more chests), Fantastic Finds (no wooden ones) and Void Sight
// (void rocks, herbs and pearls).
// Players who differ would get different floors, so the day's floors are built
// with the host's of that morning.
function mt_mines_own_look() {
    return { tr: ARI.perk_active(Perk.Treasured) ? 1 : 0, ff: ARI.perk_active(Perk.FantasticFinds) ? 1 : 0, vs: requirements_pass(Requirement.HasVoidSight) ? 1 : 0 };
}

function mt_mines_day_message() {
    var _w = mt_world_state();
    return { t: "mi", l: _w.mine_itin, k: _w[$ "mine_look"] };
}

function mt_mines_look_hold() {
    var _m = mt_mines_state();
    var _k = mt_world_state()[$ "mine_look"];
    if (_m[$ "look_own"] != undefined || !is_struct(_k)) { return; }
    _m.look_own = { has: ARI.perks[Perk.Treasured], on: ARI.perks_active[Perk.Treasured], ff_has: ARI.perks[Perk.FantasticFinds], ff_on: ARI.perks_active[Perk.FantasticFinds], check: REQ_CHECK[Requirement.HasVoidSight] };
    ARI.perks[Perk.Treasured] = _k[$ "tr"] == 1;
    ARI.perks_active[Perk.Treasured] = _k[$ "tr"] == 1;
    ARI.perks[Perk.FantasticFinds] = _k[$ "ff"] == 1;
    ARI.perks_active[Perk.FantasticFinds] = _k[$ "ff"] == 1;
    REQ_CHECK[Requirement.HasVoidSight] = _k[$ "vs"] == 1 ? function() { return true; } : function() { return false; };
}

function mt_mines_look_release() {
    var _m = mt_mines_state();
    var _o = _m[$ "look_own"];
    if (_o == undefined) { return; }
    _m.look_own = undefined;
    ARI.perks[Perk.Treasured] = _o.has;
    ARI.perks_active[Perk.Treasured] = _o.on;
    ARI.perks[Perk.FantasticFinds] = _o.ff_has;
    ARI.perks_active[Perk.FantasticFinds] = _o.ff_on;
    REQ_CHECK[Requirement.HasVoidSight] = _o.check;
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
        // An opened treasure chest stays open for whoever comes later.
        if (is_struct(_msg[$ "o"]) && _msg.o[$ "is_open"] == true) {
            if (_m.opened[$ _k] == undefined) { _m.opened[$ _k] = {}; }
            _m.opened[$ _k][$ string(_msg.x) + ":" + string(_msg.y)] = _msg;
        }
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
        var _mfk = string(_d.f);
        mt_send(_peer.id, { t: "mr", f: _d.f, l: _m.removed[$ _mfk] ?? [], o: mt_mines_opened_list(_mfk), d: _m.dead[$ _mfk] ?? [] });
    }
    if (_t == "mr" && _peer.id == __mt_rt().host_id && is_numeric(_d[$ "f"]) && is_array(_d[$ "l"])) {
        array_push(_m.pending, { f: _d.f, l: _d.l, o: is_array(_d[$ "o"]) ? _d.o : [], until: __mt_rt().frame + 600 });
        // Killed before this player was here to be told.
        var _gone = is_array(_d[$ "d"]) ? _d.d : [];
        for (var _gi = 0; _gi < min(500, array_length(_gone)); _gi++) {
            if (is_numeric(_gone[_gi])) { mt_mines_monster_died(_d.f, _gone[_gi]); }
        }
    }
    if (_t == "mi" && _peer.id == __mt_rt().host_id && is_array(_d[$ "l"])) {
        mt_world_state().mine_itin = _d.l;
        mt_world_state().mine_look = _d[$ "k"];
        _m.dead = {};    // a new day's mines: nothing is dead yet
    }
    if (_t == "mk" && is_numeric(_d[$ "f"]) && is_numeric(_d[$ "i"])) { mt_mines_state().mk_recv = (mt_mines_state()[$ "mk_recv"] ?? 0) + 1; mt_mines_monster_died(_d.f, _d.i); }
}

function mt_mines_opened_list(_k) {
    var _all = mt_mines_state().opened[$ _k];
    if (_all == undefined) { return []; }
    var _names = struct_get_names(_all);
    var _out = [];
    for (var _i = 0; _i < array_length(_names); _i++) { array_push(_out, _all[$ _names[_i]]); }
    return _out;
}

// --- Monsters on a shared floor ------------------------------------------------
// Each game spawns its floor's monsters while building it from the shared seed,
// so the same monster has the same place in the order of the floor's monster
// instances in every game. A kill is sent (`mk`: floor, index) and the others
// remove that monster without its drops: the drops belong to who killed it.
// Where the monsters stand: MtMonsters.gml.

// After the build: number this floor's monsters, drop the ones already dead.
function mt_mines_tag_monsters() {
    var _m = mt_mines_state();
    _m.mons = [];
    _m.mons_floor = undefined;
    if (!mt_mines_here()) { return; }
    // Number them by kind, then position: both games build the floor from the
    // same seed, so those agree, while instance ids need not (the order the
    // monsters were created in can differ between games).
    var _list = [];
    with (par_monster) {
        var _kind = -1;
        try { _kind = config.monster_id; } catch (_ec) {}
        array_push(_list, { inst: id, mid: _kind, px: round(x), py: round(y) });
    }
    array_sort(_list, function(_a, _b) {
        if (_a.mid != _b.mid) { return _a.mid - _b.mid; }
        if (_a.px != _b.px) { return _a.px - _b.px; }
        if (_a.py != _b.py) { return _a.py - _b.py; }
        return _a.inst - _b.inst;
    });
    _m.mons_floor = mt_mines_room();
    for (var _i = 0; _i < array_length(_list); _i++) {
        array_push(_m.mons, { i: _i, inst: _list[_i].inst, mid: _list[_i].mid, gone: false });
    }
    // The dead ones go in the next tick (mt_mines_monsters_tick): the game sets
    // up the floor's ladder score right after this, from all its monsters, and
    // until then still holds the last floor's.
    _m.dead_due = true;
    // Kills counted by the game so far are not this floor's.
    try {
        for (var _k = 0; _k < array_length(ARI.monsters_killed); _k++) { _m.killed_seen[$ string(_k)] = ARI.monsters_killed[_k]; }
    } catch (_ek) {}
}

// The monster with this number. One that appeared later has the number of the
// one it came from in it (MtMonsters.gml) and stands at the end of the list.
function mt_mines_monster(_i) {
    var _l = mt_mines_state().mons;
    if (!is_numeric(_i) || _i < 0) { return undefined; }
    if (_i < min(MT_MON_LATE, array_length(_l)) && _l[_i].i == _i) { return _l[_i]; }
    for (var _k = 0; _k < array_length(_l); _k++) { if (_l[_k].i == _i) { return _l[_k]; } }
    return undefined;
}

function mt_mines_monster_is_dead(_f, _i) {
    var _l = mt_mines_state().dead[$ string(_f)] ?? [];
    for (var _k = 0; _k < array_length(_l); _k++) { if (_l[_k] == _i) { return true; } }
    return false;
}

// Take one monster off this game's floor without its kill logic or drops.
function mt_mines_remove_monster(_i) {
    var _e = mt_mines_monster(_i);
    if (_e == undefined || _e.gone) { return; }
    _e.gone = true;
    if (!instance_exists(_e.inst)) { return; }
    try {
        // The floor's score (the ladder shows once enough monsters fell) still counts it.
        // One that came out of another counts for nothing, as in the game.
        if (_i < MT_MON_LATE) { DUNGEON_RUNNER.on_monster_destroy(_e.inst.x div 8, _e.inst.y div 8); }
        _e.inst.skip_destroy_logic = true;
        instance_destroy(_e.inst);
    } catch (_er) { mmapi_warn_rate_limited("mt_mines_monster_remove", MT_MOD, "could not remove a monster: " + string(_er)); }
}

function mt_mines_monster_died(_f, _i) {
    var _m = mt_mines_state();
    var _k = string(_f);
    if (_m.dead[$ _k] == undefined) { _m.dead[$ _k] = []; }
    var _known = false;
    for (var _j = 0; _j < array_length(_m.dead[$ _k]); _j++) { if (_m.dead[$ _k][_j] == _i) { _known = true; } }
    if (!_known && array_length(_m.dead[$ _k]) < 500) { array_push(_m.dead[$ _k], _i); }
    if (_m.mons_floor == _f && GRID != undefined && GRID.location_id == LocationId.Dungeon) { mt_mines_remove_monster(_i); }
}

// Each tick: a numbered monster that is gone while the game counted a kill of
// its kind was killed by this player: tell the others.
function mt_mines_monsters_tick() {
    var _m = mt_mines_state();
    if (_m.mons_floor == undefined || array_length(_m.mons) == 0) { return; }
    if (GRID == undefined || GRID.location_id != LocationId.Dungeon || mt_mines_room() != _m.mons_floor) {
        // Say so now and then: monsters are numbered for another room than the one this game is in.
        if (__mt_rt().frame - (_m[$ "skip_logged"] ?? -100000) > 600) {
            _m.skip_logged = __mt_rt().frame;
            var _loc = "";
            try { _loc = (GRID == undefined) ? "no grid" : string(GRID.location_id); } catch (_el) {}
            mt_log("mines: kills not watched: monsters numbered for room " + string(_m.mons_floor) + ", this game is in room " + string(mt_mines_room()) + " (" + _loc + ")");
        }
        return;
    }
    if (_m[$ "dead_due"] == true) {
        _m.dead_due = false;
        var _dead = _m.dead[$ string(_m.mons_floor)] ?? [];
        for (var _d = 0; _d < array_length(_dead); _d++) { mt_mines_remove_monster(_dead[_d]); }
    }
    for (var _i = 0; _i < array_length(_m.mons); _i++) {
        var _e = _m.mons[_i];
        if (_e.gone || instance_exists(_e.inst)) { continue; }
        _e.gone = true;
        if (_e.i >= MT_MON_LATE) {
            // The game counts no kill for these: dead if it had no health left.
            if ((_e[$ "hp"] ?? 1) <= 0) { mt_mines_tell_kill(_e.i); }
            continue;
        }
        // A mimic that was opened or fed goes by itself: no kill, but gone.
        if (_e[$ "fading"] == true) { mt_mines_tell_kill(_e.i); continue; }
        var _kk = string(_e.mid);
        var _now = 0;
        try { _now = ARI.monsters_killed[_e.mid]; } catch (_en) {}
        if (_now <= (_m.killed_seen[$ _kk] ?? 0)) {
            // A numbered monster is gone and no kill was counted for its kind:
            // not shared. Say so (a monster whose kind was unreadable at
            // numbering, or removed by something else).
            mt_log("mines: monster " + string(_i) + " (kind " + _kk + ") vanished with no kill counted: now " + string(_now) + ", seen " + string(_m.killed_seen[$ _kk] ?? 0));
        }
        if (_now > (_m.killed_seen[$ _kk] ?? 0)) {
            // One at a time: a swing or a bomb can kill two of a kind at once.
            _m.killed_seen[$ _kk] = (_m.killed_seen[$ _kk] ?? 0) + 1;
            mt_mines_tell_kill(_e.i);
        }
    }
}

function mt_mines_tell_kill(_i) {
    var _m = mt_mines_state();
    mt_mines_monster_died(_m.mons_floor, _i);
    _m.mk_sent = (_m[$ "mk_sent"] ?? 0) + 1;
    mt_send(MT_TO_ALL, { t: "mk", f: _m.mons_floor, i: _i });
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
        _ctx.runner.mt_shared = _w.mine_seed;
        mt_log("mines: using the host's itinerary, " + string(array_length(_w.mine_itin)) + " rooms");
    } catch (_e2) {
        mmapi_warn_rate_limited("mt_mines_itinerary", MT_MOD, "could not use the host's mine rooms: " + string(_e2));
    }
}

function mt_mines_on_build_begin(_ctx) {
    var _trip = undefined;
    try { _trip = _ctx.runner[$ "mt_shared"]; } catch (_er) {}
    mt_mines_state().built_shared = mt_mines_enabled() && _trip == mt_world_state().mine_seed;
    if (!mt_mines_here()) { return; }
    var _floor = is_struct(_ctx) && is_numeric(_ctx[$ "floor"]) ? _ctx.floor : mt_mines_floor();
    random_set_seed(mt_world_state().mine_seed + _floor * 7919);
    var _ms = mt_mines_state();
    _ms.seeded = true;
    _ms.seeded_frame = __mt_rt().frame;
    mt_mines_look_hold();       // given back when built, at the latest in the next tick
}

// If the floor-built event never follows a seeded build, do not leave the
// game's random numbers seeded: go back to real randomness after a while.
// The floors whose fight this player has won today. The game leaves enemy floors
// out of a later trip's list; the host's list, put back on every trip, has them.
function mt_mines_arena_won() {
    var _rt = __mt_rt();
    var _key = string(CALENDAR.time) + ":" + string(mt_farm_tag_id());
    if (_rt[$ "arena_won"] == undefined || _rt.arena_won.key != _key) { _rt.arena_won = { key: _key, floors: {} }; }
    return _rt.arena_won.floors;
}

function mt_mines_arena_tick() {
    if (DUNGEON_RUNNER == undefined || GRID == undefined || GRID.location_id != LocationId.Dungeon || !mt_mines_here()) { return; }
    if (DUNGEON_RUNNER.finished_enemy_floor == EnemyFloorState.Finished) { mt_mines_arena_won()[$ string(mt_mines_floor())] = true; }
    // A monster's blow can take a point off the reward chest in one game only.
    // The points mean nothing (a chest is never broken): full again.
    if (DUNGEON_RUNNER.finished_enemy_floor == EnemyFloorState.OnGoing && instance_exists(obj_dungeon_ladder_down)) {
        var _chest = obj_dungeon_ladder_down[$ "linked_chest"];
        if (_chest != undefined && _chest.hitpoints != _chest.prototype.max_hits) { _chest.hitpoints = _chest.prototype.max_hits; }
    }
}

function mt_mines_tick() {
    var _m = mt_mines_state();
    mt_mines_look_release();
    try { mt_mines_arena_tick(); } catch (_ea) { mmapi_warn_rate_limited("mt_mines_arena", MT_MOD, "mine fight: " + string(_ea)); }
    try { mt_mines_monsters_tick(); } catch (_em) { mmapi_warn_rate_limited("mt_mines_monsters", MT_MOD, "monster kills: " + string(_em)); }
    try { mt_monsters_tick(); } catch (_eo) { mmapi_warn_rate_limited("mt_monsters", MT_MOD, "monsters together: " + string(_eo)); }
    // Back after a lost connection on the very floor: what the others did there meanwhile
    // is in no world the host sends.
    if (!mt_sync_state().adopted) { _m.floor_asked = false; }
    else if (mt_is_guest() && _m[$ "floor_asked"] == false) {
        _m.floor_asked = true;
        if (GRID != undefined && GRID.location_id == LocationId.Dungeon && mt_mines_here()) { mt_send(MT_TO_HOST, { t: "mq", f: mt_mines_room() }); }
    }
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
    mt_mines_look_release();
    // Before the game starts the floor's fight: the same room without it, once won.
    try {
        if (mt_mines_here() && mt_mines_arena_won()[$ string(mt_mines_floor())] == true
            && DUNGEON_RUNNER.current_level().impl == DungeonImpl.Enemy) {
            DUNGEON_RUNNER.current_level().impl = DungeonImpl.Standard;
        }
    } catch (_ew) { mmapi_warn_rate_limited("mt_mines_won", MT_MOD, "won floor: " + string(_ew)); }
    try { mt_mines_tag_monsters(); } catch (_et) { mmapi_warn_rate_limited("mt_mines_tag", MT_MOD, "could not number the monsters: " + string(_et)); }
    if (mt_mines_here()) {
        var _f = mt_mines_room();
        if (mt_is_host()) { array_push(_m.pending, { f: _f, l: _m.removed[$ string(_f)] ?? [], o: mt_mines_opened_list(string(_f)), until: __mt_rt().frame + 600 }); }
        else { mt_send(MT_TO_HOST, { t: "mq", f: _f }); }
    }
    if (!_m.seeded) { return; }
    _m.seeded = false;
    // An enemy floor writes its locked reward chest (`choose(gold, silver)`)
    // after the build: keep the random numbers seeded until it is written,
    // so both games pick the same chest. Released in mt_mines_tick.
    var _enemy = false;
    try { _enemy = mt_mines_here() && DUNGEON_RUNNER != undefined && DUNGEON_RUNNER.current_level().impl == DungeonImpl.Enemy; } catch (_ee) { _enemy = false; }
    if (_enemy) {
        random_set_seed(mt_world_state().mine_seed + mt_mines_floor() * 7919 + 1);
        _m.chest_seed_until = __mt_rt().frame + 180;
        return;
    }
    // On any other floor the game now rolls how much must be broken or beaten
    // for the ladder: the same in every game. Released in the next tick.
    random_set_seed(mt_world_state().mine_seed + mt_mines_floor() * 7919 + 1);
    _m.chest_seed_until = __mt_rt().frame + 1;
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
            var _opened = _e[$ "o"] ?? [];
            for (var _o = 0; _o < array_length(_opened); _o++) {
                if (is_struct(_opened[_o])) { mt_sync_apply_change("wo", _opened[_o]); }
            }
            mt_log("mines: removed " + string(array_length(_e.l)) + " objects already gone on floor " + string(_e.f));
        }
        if (_ready || __mt_rt().frame > _e.until) { array_delete(_m.pending, _i, 1); }
    }
}

function mt_mines_state() {
    var _rt = __mt_rt();
    if (_rt[$ "mines"] == undefined) { _rt.mines = { seeded: false, removed: {}, pending: [], mons: [], mons_floor: undefined, killed_seen: {}, dead: {}, opened: {}, built_shared: false }; }
    return _rt.mines;
}

// Host: the setting and a fresh seed each morning.
function mt_mines_host_set(_on) {
    if (!mt_is_host()) { return; }
    var _w = mt_world_state();
    _w.mines = _on;
    mt_farm_state().mines_pref = _on;   // saved in the host tag, restored when hosting again
    _w.time_sent_frame = -100000;
    // Switched off and on again, or this game's companion restarted: the day's
    // floors stay as they are, somebody may be standing on one.
    if (_on && _w.mine_itin == undefined && !mt_mines_restore()) { mt_mines_host_make(); }
}

// Session reset: remember the day's floors.
function mt_mines_keep(_old) {
    if (_old == undefined || _old[$ "mine_itin"] == undefined || CALENDAR == undefined) { return; }
    __mt_rt().mine_keep = { fid: mt_farm_tag_id(), cal: CALENDAR.time, seed: _old.mine_seed, itin: _old.mine_itin, look: _old[$ "mine_look"] };
}

function mt_mines_restore() {
    var _k = __mt_rt()[$ "mine_keep"];
    if (_k == undefined || !is_string(_k.fid) || _k.fid == "" || _k.fid != mt_farm_tag_id() || _k.cal != CALENDAR.time) { return false; }
    var _w = mt_world_state();
    _w.mine_seed = _k.seed;
    _w.mine_itin = _k.itin;
    _w.mine_look = _k.look;
    mt_send(MT_TO_ALL, mt_mines_day_message());
    mt_log("mines: the day's floors are kept");
    return true;
}
