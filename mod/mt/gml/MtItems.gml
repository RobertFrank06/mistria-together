// Mistria Together - MtItems.gml: dropped items and chest locks.
// SPDX-License-Identifier: GPL-3.0-or-later
//
// Dropped items: every stack dropped in a shared location gets an id and is
// shown to everybody there. The first player to pick one up gets it: the local
// pickup is held for a moment (the item's own kill timer) while the host
// decides. Chests and the shipping bin are open for one player at a time: the
// bed-style interaction takeover asks the host for a lock first.
// Messages: id (an item appeared), ic (claim), cg / cd (granted / denied),
// ix (gone), kl / kg / kd / kr (chest lock request / granted / denied / release).

function mt_items_state() {
    var _rt = __mt_rt();
    if (_rt[$ "items"] == undefined) {
        _rt.items = {
            counter: 0,
            sess: irandom(99999),   // keeps ids unique across reconnects
            meta: {},           // host: gid -> the `id` message, to restore items after a scene
            was_cut: false,
            dbg_events: 0,      // items.dropped events seen
            dbg_tagged: 0,      // stacks tagged
            tracked: {},        // gid -> { inst, claim }
            by_inst: {},        // string(instance id) -> gid
            drops: [],          // drops seen this frame, tagged next frame
            live: {},           // host: gid -> true while nobody has claimed it
            locks: {},          // host: chest key -> peer id
            held: "",           // chest key this player has locked
            held_node: undefined,
            ok_key: "",         // lock granted: let the next interaction through
            lock_wait: "",      // chest key being requested
            lock_node: undefined,
            lock_grid: undefined,   // the room it was requested in
        };
    }
    return _rt.items;
}

function mt_items_reset() {
    // The lock goes with the session: an open chest menu must not outlive it,
    // or a second player is let into the same chest (X27).
    try {
        var _sm = ANCHOR.get_menu(Menu.Storage);
        if (_sm != undefined) { _sm.close(); }
    } catch (_e) {}
    mt_items_give_back();
    try { mt_items_drop_claims(); }
    catch (_e2) { mmapi_warn_rate_limited("mt_items_claims", MT_MOD, "could not settle item claims: " + string(_e2)); }
    // What this player dropped since the line went dead stays its own.
    var _old = __mt_rt()[$ "items"];
    __mt_rt().items = undefined;
    if (_old != undefined && _old[$ "cut_drops"] != undefined && mt_farm_is_farmhand()) {
        var _new = mt_items_state();
        _new.cut_drops = _old.cut_drops;
        _new.cut_own = _old[$ "cut_own"] ?? {};
        _new.cut_seen = _old[$ "cut_seen"] ?? {};
    }
}

// Farmhand: an item on its way into the bag whose claim the host never answered
// is still the host's, and lies there again after the return. Without the claim
// to hold it the game would hand it out here as well.
function mt_items_drop_claims() {
    var _it = __mt_rt()[$ "items"];
    if (_it == undefined || !mt_farm_is_farmhand()) { return; }
    var _all = mt_items_all();
    for (var _i = 0; _i < array_length(_all); _i++) {
        var _gid = _it.by_inst[$ string(_all[_i].id)];
        var _t = _gid == undefined ? undefined : _it.tracked[$ _gid];
        if ((_it[$ "cut_own"] ?? {})[$ string(_all[_i].id)] != undefined) { continue; }      // the host never heard of it
        if (_t != undefined && _t.claim == "pending") { instance_destroy(_all[_i]); }
    }
}

// Host: playing on alone, or no longer hosting. The items this mod keeps track
// of for rooms nobody stands in go back to the game's own lists, or they would
// be gone: the list lives only as long as others are here.
// The host saves in the middle of the day: what lies in other rooms is only in this
// mod's list then, and would not be in the save. Put it there for the save alone.
function mt_items_before_save() {
    if (!mt_is_host()) { return; }
    mt_items_after_save();
    mt_items_state().save_put = mt_items_park_untaken();
}

function mt_items_after_save() {
    var _it = mt_items_state();
    var _put = _it[$ "save_put"];
    if (_put == undefined) { return; }
    _it.save_put = undefined;
    for (var _i = 0; _i < array_length(_put); _i++) {
        var _lost = _put[_i].grid.lost_items;
        for (var _k = _lost.count() - 1; _k >= 0; _k--) {
            if (_lost.get(_k) == _put[_i].e) { _lost.remove(_k); }
        }
    }
}

function mt_items_give_back() {
    var _it = __mt_rt()[$ "items"];
    if (_it == undefined) { return; }
    _it.room_seen = undefined;      // `live` goes: nothing may pass for taken
    if (array_length(struct_get_names(_it.meta)) == 0) { return; }
    try { mt_items_park_untaken(); }
    catch (_e) { mmapi_warn_rate_limited("mt_items_give_back", MT_MOD, "could not give items back to their rooms: " + string(_e)); }
    _it.live = {};
    _it.meta = {};
    _it.tracked = {};
    _it.by_inst = {};
    _it.drops = [];
}

function mt_items_active() {
    return mt_night_active() && GRID != undefined && mt_sync_grid_shared(GRID);
}

// Every obj_item instance, as references that stay valid.
function mt_items_all() {
    var _out = [];
    with (obj_item) { array_push(_out, self); }
    return _out;
}

// The live instance for a tagged drop (looked up fresh: stored references go stale).
function mt_items_find(_gid) {
    var _by = mt_items_state().by_inst;
    with (obj_item) {
        if (_by[$ string(id)] == _gid) { return self; }
    }
    return undefined;
}

// --- dropped items ---------------------------------------------------------------------------

function mt_items_on_dropped(_ctx) {
    mt_items_state().dbg_events += 1;
    if (mt_sync_cut_off(false)) {
        // What this player drops while cut off is its own to take back.
        var _cd = mt_items_state();
        if (_cd[$ "cut_drops"] == undefined) { _cd.cut_drops = []; }
        array_push(_cd.cut_drops, { x: _ctx.x, y: _ctx.y });
        // A line that is only quiet may come back: then the others hear of it.
        if (!__mt_rt().online) { return; }
    }
    if (!mt_items_active()) { return; }
    var _from = undefined;
    try { _from = mt_items_source(_ctx.x, _ctx.y); } catch (_e) { mmapi_warn_rate_limited("mt_items_source", MT_MOD, "could not tell where an item came from: " + string(_e)); }
    array_push(mt_items_state().drops, { x: _ctx.x, y: _ctx.y, o: _from });
}

// The game tells only of what `drop_item` makes. What is thrown out of the bag, shaken
// out of a tree, dug or crafted, and furniture taken up, it creates directly.
// What appears at the player's own feet (a catch, what did not fit in the bag) is theirs
// for a moment first.
#macro MT_OWN_FRAMES 180

function mt_items_on_created(_inst) {
    var _it = mt_items_state();
    if (_it[$ "spawning"] == true || !instance_exists(obj_ari) || !(mt_items_active() || mt_sync_cut_off(false))) { return; }
    if (has_flag(PAUSE_STATUS, PauseStatus.CUTSCENE) || TAXI.is_traveling()) { return; }
    for (var _i = 0; _i < array_length(_it.drops); _i++) { if (_it.drops[_i].x == _inst.x && _it.drops[_i].y == _inst.y) { return; } }
    if (mt_sync_cut_off(false)) {
        if (_it[$ "cut_drops"] == undefined) { _it.cut_drops = []; }
        array_push(_it.cut_drops, { x: _inst.x, y: _inst.y });
        if (!__mt_rt().online) { return; }
    }
    var _own = obj_ari.fsm.current_state_id() != PlayerState.ThrowItem && point_distance(_inst.x, _inst.y, obj_ari.x, obj_ari.y) < 4;
    var _from = undefined;
    if (!_own) { try { _from = mt_items_source(_inst.x, _inst.y); } catch (_e) { mmapi_warn_rate_limited("mt_items_source", MT_MOD, "could not tell where an item came from: " + string(_e)); } }
    if (_it[$ "born"] == undefined) { _it.born = []; }
    array_push(_it.born, { inst: _inst, o: _from, at: __mt_rt().frame, own: _own, grid: GRID, x: _inst.x, y: _inst.y });
}

function mt_items_tag_born() {
    var _it = mt_items_state();
    var _list = _it[$ "born"];
    if (_list == undefined || array_length(_list) == 0) { return; }
    _it.born = [];
    var _now = __mt_rt().frame;
    for (var _i = 0; _i < array_length(_list); _i++) {
        var _b = _list[_i];
        if (!instance_exists(_b.inst)) { mt_items_left_behind(_b); continue; }
        if (_it.by_inst[$ string(_b.inst.id)] != undefined) { continue; }
        // One the game puts back when a room is entered starts at 60.
        if (_b[$ "seen"] != true && _b.inst.v_counter >= 50) { continue; }
        _b.seen = true;
        if (_b.own && (_now - _b.at < MT_OWN_FRAMES || _b.inst.kill_timer != -1)) { array_push(_it.born, _b); continue; }
        mt_items_tag(_b.inst, _b.o);
    }
}

// A farmhand walked out before an item at its feet was told to the others: the game
// parked it in that room's list, in this game only. It lies there for everyone now.
// (The host does this for its own in mt_items_adopt_lost.)
function mt_items_left_behind(_b) {
    if (mt_is_host() || _b.grid == GRID || !mt_sync_grid_shared(_b.grid) || _b.grid.location_id == LocationId.Dungeon) { return; }
    var _lost = _b.grid[$ "lost_items"];
    if (_lost == undefined) { return; }
    var _it = mt_items_state();
    for (var _i = 0; _i < _lost.count(); _i++) {
        var _e = _lost.get(_i);
        if (_e.items.count() == 0 || point_distance(_e.x, _e.y, _b.x, _b.y) > 24) { continue; }
        // One the others know of already: mt_items_unpark takes that out.
        var _known = false;
        var _seen = _it[$ "room_seen"];
        if (_seen != undefined && _seen.grid == _b.grid) {
            for (var _j = 0; _j < array_length(_seen.list); _j++) {
                if (_seen.list[_j].item == _e.items.first().item_id && point_distance(_e.x, _e.y, _seen.list[_j].x, _seen.list[_j].y) <= 8) { _known = true; }
            }
        }
        if (_known) { continue; }
        var _items = mt_items_serialize(_e);
        _it.counter += 1;
        var _gid = string(__mt_rt().self_id) + "-" + string(_it.sess) + "-" + string(_it.counter);
        mt_send(MT_TO_ALL, { t: "id", gid: _gid, g: mt_sync_grid_ref(_b.grid), x: _e.x, y: _e.y, fx: _e.x, fy: _e.y, items: _items });
        _lost.remove(_i);
        return;
    }
}

function mt_items_serialize(_inst) {
    var _out = [];
    for (var _i = 0; _i < _inst.items.count(); _i++) { var _se = _inst.items.get(_i).serialize(); mt_photo_pack_item(_se); array_push(_out, _se); }
    return _out;
}

// Tag the instances a drop just created and announce them.
function mt_items_tag_new() {
    var _it = mt_items_state();
    var _drops = _it.drops;
    _it.drops = [];
    if (array_length(_drops) == 0) { return; }
    var _fresh = [];
    var _all = mt_items_all();
    for (var _a = 0; _a < array_length(_all); _a++) {
        var _cand = _all[_a];
        if (_it.by_inst[$ string(_cand.id)] != undefined) { continue; }
        var _near = 48;
        var _drop = undefined;
        for (var _d = 0; _d < array_length(_drops); _d++) {
            var _far = point_distance(_cand.x, _cand.y, _drops[_d].x, _drops[_d].y);
            if (_far < _near) { _near = _far; _drop = _drops[_d]; }
        }
        if (_drop != undefined) { array_push(_fresh, [_cand, _drop.o]); }
    }
    for (var _f = 0; _f < array_length(_fresh); _f++) { mt_items_tag(_fresh[_f][0], _fresh[_f][1]); }
}

// Give one item on the ground an id and tell the others about it.
function mt_items_tag(_inst, _source = undefined) {
    var _it = mt_items_state();
    _it.counter += 1;
    var _gid = string(__mt_rt().self_id) + "-" + string(_it.sess) + "-" + string(_it.counter);
    _it.by_inst[$ string(_inst.id)] = _gid;
    _it.dbg_tagged += 1;
    _it.tracked[$ _gid] = { claim: "none" };
    if (mt_is_host()) { _it.live[$ _gid] = true; }
    var _msg = {
        t: "id", gid: _gid, g: mt_sync_grid_ref(GRID), x: _inst.x, y: _inst.y,
        fx: _inst.final_x, fy: _inst.final_y, items: mt_items_serialize(_inst),
    };
    if (_source != undefined) { _msg.o = _source; }     // the object it fell out of
    if (mt_is_host()) { _it.meta[$ _gid] = _msg; }
    try {
        mt_send(MT_TO_ALL, _msg);
    } catch (_e) { mmapi_warn_rate_limited("mt_items_id", MT_MOD, "could not announce a dropped item: " + string(_e)); }
}

function mt_items_on_id(_peer, _d) {
    var _it = mt_items_state();
    // An announcement this game cannot read is dropped here: the host would
    // otherwise replay it to everybody entering the room all day (X7).
    if (!is_string(_d[$ "gid"]) || !is_numeric(_d[$ "x"]) || !is_numeric(_d[$ "y"]) || !is_array(_d[$ "items"])) { return; }
    try {
        for (var _v = 0; _v < array_length(_d.items); _v++) { mt_photo_unpack_item(_d.items[_v]); deserialize_live_item(_d.items[_v]); }
    } catch (_e) {
        mmapi_warn_rate_limited("mt_items_bad_id", MT_MOD, "ignored an item announcement it could not read: " + string(_e));
        return;
    }
    if (mt_is_host()) {
        _d.from = _peer.id;
        _d.at = __mt_rt().frame;
        if (mt_items_is_double(_d)) { mt_send(MT_TO_ALL, { t: "ix", gid: _d.gid, by: -1 }); return; }
        _it.live[$ _d.gid] = true;
        _it.meta[$ _d.gid] = _d;
    }
    if (_it.tracked[$ _d.gid] != undefined && mt_items_find(_d.gid) != undefined) { return; }
    mt_items_spawn(_d);
}

// The object of this room that something just fell out of, at the point the game drops
// it: [root x, root y], with a third number for a tree that hit the ground. Undefined
// when it came from elsewhere (a bag, a monster, a letter).
function mt_items_source(_x, _y) {
    var _tree = undefined;
    with (obj_falling_tree) { if (abs(x - _x) < 0.01 && abs(y - _y) < 0.01) { _tree = self; } }
    // It slid up to a cell to the side while it fell.
    if (_tree != undefined) { return [round(_x / MT_CELL) - 3, round((_y - 26) / MT_CELL), 1]; }
    var _s = mt_sync_state();
    var _same = _s.grid == GRID && _s.oid != undefined;
    var _w = GRID.dims.x;
    var _best = undefined;
    var _near = 1000000;
    for (var _cy = max(0, _y div MT_CELL - 6); _cy <= min(GRID.dims.y - 1, _y div MT_CELL + 6); _cy++) {
        for (var _cx = max(0, _x div MT_CELL - 6); _cx <= min(_w - 1, _x div MT_CELL + 6); _cx++) {
            var _ni = _cy * _w + _cx;
            if (GRID.node_object_id[_ni] != undefined) {
                // Still there: some drop first and go then.
                var _n = GRID.node_parent[_ni];
                var _r = _n[$ "renderer"];
                if (_r != undefined && instance_exists(_r) && _r.x == _x && _r.y == _y) { return [_n.top_left_x, _n.top_left_y]; }
            } else if (_same && _s.oid[_ni] != undefined) {
                // Gone in this very moment: the change detection has not looked yet.
                var _d = point_distance(_x, _y, (_cx + 0.5) * MT_CELL, (_cy + 0.5) * MT_CELL);
                if (_d < _near) { _near = _d; _best = [_s.rx[_ni], _s.ry[_ni]]; }
            }
        }
    }
    return _best;
}

// Host: `_who` broke, felled or picked something that somebody else had already
// changed (mt_sync_host_receive). What fell out of that very object in that game is a
// second time the same: gone for everybody. It may be told before or after; the wood
// of a tree comes when it hits the ground.
#macro MT_DOUBLE_FRAMES 120

function mt_items_take_double(_who, _d) {
    // Its coins were granted by the host, which marked it used itself.
    var _grid = mt_sync_find_grid(_d.g);
    var _ni = _grid == undefined ? undefined : mt_sync_find_by_root(_grid, _d.x, _d.y);
    if (_ni != undefined && _grid.node_object_id[_ni] == ObjectId.TesseraeTree) { return; }
    var _it = mt_items_state();
    if (_it[$ "doubles"] == undefined) { _it.doubles = []; }
    var _now = __mt_rt().frame;
    for (var _k = array_length(_it.doubles) - 1; _k >= 0; _k--) { if (_it.doubles[_k].until < _now) { array_delete(_it.doubles, _k, 1); } }
    array_push(_it.doubles, { who: _who, g: json_stringify(_d.g), x: _d.x, y: _d.y, tree: mt_sync_msg_tree(_d) == true, until: _now + MT_DOUBLE_FRAMES });
    var _names = struct_get_names(_it.meta);
    for (var _i = 0; _i < array_length(_names); _i++) {
        var _m = _it.meta[$ _names[_i]];
        if (_it.live[$ _names[_i]] != true || _m[$ "from"] != _who || !mt_items_is_double(_m)) { continue; }
        struct_remove(_it.live, _names[_i]);
        struct_remove(_it.meta, _names[_i]);
        mt_items_remove(_names[_i]);
        mt_send(MT_TO_ALL, { t: "ix", gid: _names[_i], by: -1 });
    }
}

function mt_items_is_double(_m) {
    var _list = mt_items_state()[$ "doubles"] ?? [];
    var _o = _m[$ "o"];
    if (array_length(_list) == 0 || !is_array(_o) || array_length(_o) < 2) { return false; }
    var _now = __mt_rt().frame;
    var _g = json_stringify(_m.g);
    for (var _i = 0; _i < array_length(_list); _i++) {
        var _l = _list[_i];
        if (_l.who != _m[$ "from"] || _l.until < _now || _now - (_m[$ "at"] ?? 0) > MT_DOUBLE_FRAMES || _l.g != _g) { continue; }
        if (array_length(_o) > 2 ? (_l.tree && abs(_l.x - _o[0]) <= 2 && abs(_l.y - _o[1]) <= 1) : (_l.x == _o[0] && _l.y == _o[1])) { return true; }
    }
    return false;
}

function mt_items_spawn(_d) {
    var _it = mt_items_state();
    var _grid = mt_sync_find_grid(_d.g);
    if (_grid == undefined) { return; }
    var _items = [];
    for (var _i = 0; _i < array_length(_d.items); _i++) { mt_photo_unpack_item(_d.items[_i]); array_push(_items, deserialize_live_item(_d.items[_i])); }
    if (_grid != GRID) {
        // Nobody is here to see it. It is not parked in the room's own
        // `lost_items` (that copy had no id, so it could still be picked up
        // after the item was taken, duplicating it); the host's live list
        // brings it back when somebody enters the room (mt_items_enter_room).
        return;
    }
    _it.spawning = true;
    var _inst = instance_create_layer(_d.x, _d.y, "Instances", obj_item);
    _it.spawning = false;
    _inst.final_x = _d.fx;
    _inst.final_y = _d.fy;
    try { _inst.setup(ListFromArray(_items)); }
    catch (_e) {
        // Half made it would stop the whole game in its next step.
        instance_destroy(_inst);
        throw _e;
    }
    _it.by_inst[$ string(_inst.id)] = _d.gid;
    _it.tracked[$ _d.gid] = { claim: "none" };
}

// After a scene (which clears the room's loose items) the host's list brings them back.
// `_g` is the grid the receiver stands in: a guest's request names its own
// (the host may be elsewhere, X23).
function mt_items_restore(_to, _g = undefined) {
    var _it = mt_items_state();
    var _here = json_stringify(is_array(_g) ? _g : mt_sync_grid_ref(GRID));
    var _mine = _to == __mt_rt().self_id;
    var _by = _it.by_inst;
    var _present = {};          // looked up once, not once per item
    if (_mine) {
        with (obj_item) {
            var _pg = _by[$ string(id)];
            if (_pg != undefined) { _present[$ _pg] = true; }
        }
    }
    var _names = struct_get_names(_it.meta);
    for (var _i = 0; _i < array_length(_names); _i++) {
        var _gid = _names[_i];
        var _d = _it.meta[$ _gid];
        if (_it.live[$ _gid] != true || json_stringify(_d.g) != _here) { continue; }
        if (_mine) {
            if (_present[$ _gid] == undefined) { mt_items_spawn(_d); }
        } else {
            mt_send(_to, _d);
        }
    }
}

// The game parks every item of a room its player leaves in that grid's
// `lost_items` and puts them there again on return. Who takes one meanwhile is
// known by its id only, so the shared ones are taken out of the list again
// here: the host's own list brings back what still lies there (`il`). The host
// keeps its parked copies of what nobody took (they are saved), except those
// taken between leaving the room and now.
function mt_items_note_room() {
    var _it = mt_items_state();
    if (GRID == undefined || TAXI.itinerary != undefined) { return; }
    var _seen = _it[$ "room_seen"];
    if (_seen != undefined && _seen.grid != GRID) {
        _it.room_seen = undefined;
        mt_items_unpark(_seen);
        if (mt_is_host()) { mt_items_adopt_lost(); }
    }
    var _list = [];
    with (obj_item) {
        var _gid = _it.by_inst[$ string(id)];
        // One on its way into the bag is this player's if the host says so.
        if (_gid != undefined && _it.tracked[$ _gid] != undefined && _it.tracked[$ _gid].claim == "none") { array_push(_list, { gid: _gid, x: x, y: y, item: item_id }); }
    }
    _it.room_seen = { grid: GRID, list: _list };
}

function mt_items_unpark(_seen) {
    var _lost = _seen.grid[$ "lost_items"];
    if (_lost == undefined || _lost.count() == 0) { return; }
    var _it = mt_items_state();
    var _keep = [];
    var _done = {};
    for (var _i = 0; _i < _lost.count(); _i++) {
        var _e = _lost.get(_i);
        var _out = false;
        for (var _j = 0; _j < array_length(_seen.list); _j++) {
            var _s = _seen.list[_j];
            if (_done[$ string(_j)] == true || _e.items.count() == 0 || _e.items.first().item_id != _s.item) { continue; }
            if (point_distance(_e.x, _e.y, _s.x, _s.y) > 8) { continue; }
            _done[$ string(_j)] = true;
            _out = !mt_is_host() || _it.live[$ _s.gid] != true;
            break;
        }
        if (!_out) { array_push(_keep, _e); }
    }
    if (array_length(_keep) == _lost.count()) { return; }
    _lost.clear();
    for (var _k = 0; _k < array_length(_keep); _k++) { _lost.push(_keep[_k]); }
}

// The local player is collecting an item: hold it until the host agrees.
function mt_items_scan_pickups() {
    var _it = mt_items_state();
    var _all = mt_items_all();
    var _seen = {};
    // Forgetting items that are gone can wait a moment; a pickup cannot.
    var _tidy = __mt_rt().frame % 15 == 0;
    for (var _i = 0; _i < array_length(_all); _i++) {
        var _inst = _all[_i];
        // An item destroyed since the list was made (picked up by the game
        // itself): reading it throws "expired instance" and would skip the
        // cleanup below.
        if (!instance_exists(_inst)) { continue; }
        var _gid = _it.by_inst[$ string(_inst.id)];
        if (_gid == undefined) { continue; }
        var _t = _it.tracked[$ _gid];
        if (_t == undefined) { continue; }
        if (_tidy) { _seen[$ _gid] = true; }
        if (_t.claim == "granted" && _inst.kill_timer == -1) {
            // Granted, but the bag was full by then: it lies here again, for
            // everybody (the others were told it is gone).
            struct_remove(_it.tracked, _gid);
            struct_remove(_it.by_inst, string(_inst.id));
            mt_items_tag(_inst);
            if (_tidy) { _seen[$ _it.by_inst[$ string(_inst.id)]] = true; }
            continue;
        }
        try {
            if (_inst.kill_timer == -1 || _t.claim == "granted") { continue; }
            var _kt = _inst.kill_target;
            // Into this player's bag, or thrown into a chest.
            if (_kt == undefined || !instance_exists(_kt) || (_kt.object_index != obj_ari && !_inst.thrown_by_ari)) { continue; }
        } catch (_ek) { continue; }
        if (_t.claim == "none") {
            _t.claim = "pending";
            if (mt_is_host()) { mt_items_host_claim(_gid, __mt_rt().self_id); }
            else { mt_send(MT_TO_HOST, { t: "ic", gid: _gid }); }
        }
        // The host's answer can come at once and destroy the item (a claim lost).
        if (_t.claim == "pending" && instance_exists(_inst)) { _inst.kill_timer = max(_inst.kill_timer, 3); }
    }
    if (!_tidy) { return; }
    var _names = struct_get_names(_it.tracked);
    for (var _n = 0; _n < array_length(_names); _n++) {
        if (_seen[$ _names[_n]] == undefined) { struct_remove(_it.tracked, _names[_n]); }
    }
}

function mt_items_host_claim(_gid, _who) {
    var _it = mt_items_state();
    var _rt = __mt_rt();
    var _granted = _it.live[$ _gid] == true;
    if (_granted) {
        struct_remove(_it.live, _gid);
        struct_remove(_it.meta, _gid);
        mt_send(MT_TO_ALL, { t: "ix", gid: _gid, by: _who });
    }
    if (_who == _rt.self_id) { mt_items_answer(_gid, _granted); }
    else if (_granted) {
        mt_send(_who, { t: "cg", gid: _gid });
        // `ix` goes to the others only: the host's own copy goes here, or it
        // stays and becomes a second item when the host leaves the room.
        mt_items_remove(_gid);
    }
    else { mt_send(_who, { t: "cd", gid: _gid }); }
}

function mt_items_answer(_gid, _granted) {
    var _t = mt_items_state().tracked[$ _gid];
    if (_t == undefined) { return; }
    if (_granted) { _t.claim = "granted"; return; }
    // Somebody else got there first: the item just goes away.
    mt_items_remove(_gid);
}

function mt_items_remove(_gid) {
    var _inst = mt_items_find(_gid);
    if (_inst != undefined) { _inst.picked_up = true; instance_destroy(_inst); }
    struct_remove(mt_items_state().tracked, _gid);
}

// --- chest locks ------------------------------------------------------------------------------

function mt_items_chest_key(_node) {
    return json_stringify(mt_sync_grid_ref(GRID)) + "@" + string(_node.top_left_x) + ":" + string(_node.top_left_y);
}

// Objects that hold items and open the storage menu: chests, the shipping bin,
// apiaries and other factories, the animals' feeder.
function mt_items_is_storage(_node) {
    if (_node[$ "inventory"] == undefined) { return false; }
    return _node.prototype[$ "interaction_chest"] != undefined || _node.prototype[$ "factory"] != undefined || _node.object_id == ObjectId.AutoFeeder;
}

// The box of a quest this player does not have at that stage: the game looks the
// quest up to build the menu, and stops when it is not there.
function mt_items_foreign_quest_box(_node) {
    if (_node.object_id != ObjectId.TurnInBox || _node[$ "building_box"] != undefined) { return false; }
    var _q = _node[$ "quest_id"];
    if (_q == undefined || !QUEST_LOG.active.contains_key(_q)) { return true; }
    var _active = QUEST_LOG.active.get(_q);
    return _active.quest.tasks.get(_active.current_stage).requirements[Requirement.SuppliedItems] == undefined;
}

// Each player has the town's repair quests for themselves, but the box stands in
// the shared world: the first to hand in takes it away. Whoever still needs it
// gets it back, or the journal looks into a box that is not there.
// Two quests can use the same cell, and players can be at different ones: each
// game names the box after its own quest (never sent, mt_sync_object_data). The
// name has to be there before the stage starts, or the game stops with an error.
// `_look`: the check of every second, which puts a box back that stays away. Not
// at once: whoever handed in takes the box away first, and the word that the
// quest is done for everyone comes a moment later (MtStory.gml).
function mt_items_quest_boxes(_look = false) {
    var _it = mt_items_state();
    var _story = mt_story_state();
    if (_it[$ "box_gone"] == undefined) { _it.box_gone = {}; }
    var _names = QUEST_LOG.active.keys();
    var _claimed = {};
    for (var _ahead = 0; _ahead <= 1; _ahead++) {
        for (var _i = 0; _i < array_length(_names); _i++) {
            var _active = QUEST_LOG.active.get(_names[_i]);
            var _stage = _active.current_stage + _ahead;
            if (_stage >= _active.quest.tasks.count()) { continue; }
            var _req = _active.quest.tasks.get(_stage).requirements[Requirement.SuppliedItems];
            if (_req == undefined) { continue; }
            for (var _j = 0; _j < array_length(_req); _j++) {
                if (_req[_j].type != SupplyType.Chest) { continue; }
                var _cell = string(_req[_j].point);
                if (_claimed[$ _cell] == true) { continue; }
                _claimed[$ _cell] = true;
                var _point = trellis_point_location_position(_req[_j].point);
                var _grid = GRIDS[_point.location_id];
                var _ni = _grid.node_index_for_cell(_point.pos.x div 8, _point.pos.y div 8);
                if (_grid.node_object_id[_ni] == ObjectId.TurnInBox) {
                    _grid.node_parent[_ni].quest_id = _names[_i];
                    _it.box_gone[$ _cell] = 0;
                    continue;
                }
                if (_ahead == 1 || !_look || array_length(_story.due) > 0 || array_length(_story.quests) > 0) { continue; }
                _it.box_gone[$ _cell] = (_it.box_gone[$ _cell] ?? 0) + 1;
                if (_it.box_gone[$ _cell] < 4) { continue; }
                _it.box_gone[$ _cell] = 0;
                var _box = _grid.write_node(_point.pos.x div 8, _point.pos.y div 8, ObjectId.TurnInBox);
                if (_box != undefined) { _box.quest_id = _names[_i]; mt_log("quest box of " + string(_names[_i]) + " put back"); }
            }
        }
    }
}

// object.interact: storage chests and the shipping bin are used by one player at a time.
function mt_items_on_interact(_node) {
    try {
        if (mt_items_foreign_quest_box(_node)) {
            mt_ui_toast("This box belongs to a quest you do not have.");
            return true;
        }
    } catch (_eq) { mmapi_warn_rate_limited("mt_quest_box", MT_MOD, "could not check the quest box: " + string(_eq)); }
    if (!mt_night_active()) {
        // Nobody to lock it against yet; see mt_items_lock_open_chest.
        if (mt_items_is_storage(_node)) { mt_items_state().solo_node = _node; }
        return undefined;
    }
    try {
        if (_node.object_id == ObjectId.TesseraeTree) { return mt_items_tree_interact(_node); }
        if (!mt_items_is_storage(_node) || !mt_sync_grid_shared(GRID)) { return undefined; }
        var _it = mt_items_state();
        var _key = mt_items_chest_key(_node);
        if (_it.ok_key == _key) { _it.ok_key = ""; _it.held = _key; _it.held_node = _node; return undefined; }
        if (_it.held == _key) { return undefined; }
        if (_it.lock_wait != "") { return true; }
        if (mt_is_host()) {
            var _holder = _it.locks[$ _key];
            mt_log("chest: host interacts, key " + _key + ", holder " + string(_holder));
            if (_holder != undefined && _holder != __mt_rt().self_id) {
                mt_ui_toast("In use by " + mt_peer_name(_holder));
                return true;
            }
            _it.locks[$ _key] = __mt_rt().self_id;
            _it.held = _key;
            _it.held_node = _node;
            return undefined;
        }
        _it.lock_wait = _key;
        _it.lock_frame = __mt_rt().frame;
        _it.lock_node = _node;
        _it.lock_grid = GRID;
        mt_send(MT_TO_HOST, { t: "kl", k: _key });
        return true;
    } catch (_e) {
        mmapi_warn_rate_limited("mt_items_interact", MT_MOD, "chest lock failed: " + string(_e));
        return undefined;
    }
}

// A Tesserae Tree on a shared grid gives its coins once: the host decides. A
// guest asks first (`tq`) and shakes only when the host grants it (`tg`); the
// host marks the tree used when it grants, so its own shake is refused too.
function mt_items_tree_interact(_node) {
    if (mt_is_host() || !mt_sync_grid_shared(GRID)) { return undefined; }
    var _it = mt_items_state();
    var _key = mt_items_chest_key(_node);
    if (_it[$ "tree_ok"] == _key) { _it.tree_ok = ""; return undefined; }
    if ((_it[$ "tree_wait"] ?? "") != "") { return true; }
    _it.tree_wait = _key;
    _it.tree_node = _node;
    _it.tree_frame = __mt_rt().frame;
    mt_send(MT_TO_HOST, { t: "tq", g: mt_sync_grid_ref(GRID), x: _node.top_left_x, y: _node.top_left_y });
    return true;
}

// Host: a player left before saying it shook the tree it was granted: ready again.
function mt_items_tree_reopen(_id) {
    var _it = mt_items_state();
    var _o = _it[$ "tree_open"] == undefined ? undefined : _it.tree_open[$ string(_id)];
    if (_o == undefined) { return; }
    struct_remove(_it.tree_open, string(_id));
    var _grid = mt_sync_find_grid(_o.g);
    var _ni = _grid == undefined ? undefined : mt_sync_find_by_root(_grid, _o.x, _o.y);
    if (_ni == undefined) { return; }
    var _n = _grid.node_parent[_ni];
    if (_n.object_id == ObjectId.TesseraeTree && _n[$ "day_count"] == 0) { _n.day_count = _o.was; }
}

function mt_items_tree_request(_peer, _d) {
    if (_d[$ "got"] == -1) { mt_items_tree_reopen(_peer.id); return; }
    var _it = mt_items_state();
    var _granted = false;
    var _grid = mt_sync_find_grid(_d.g);
    if (_grid != undefined && is_numeric(_d[$ "x"]) && is_numeric(_d[$ "y"])) {
        var _ni = mt_sync_find_by_root(_grid, _d.x, _d.y);
        if (_ni != undefined) {
            var _n = _grid.node_parent[_ni];
            if (_n != undefined && _n.object_id == ObjectId.TesseraeTree) {
                if (_d[$ "got"] == 1) {
                    // It had its coins after all; only the word of it was lost.
                    if (_d[$ "day"] == CALENDAR.time) { _n.day_count = 0; }
                } else if ((_n[$ "day_count"] ?? 0) >= 3) {
                    if (_it[$ "tree_open"] == undefined) { _it.tree_open = {}; }
                    _it.tree_open[$ string(_peer.id)] = { g: _d.g, x: _d.x, y: _d.y, was: _n.day_count };
                    _n.day_count = 0;
                    _granted = true;
                }
            }
        }
    }
    if (_d[$ "got"] == 1) {
        if (_it[$ "tree_open"] != undefined && struct_exists(_it.tree_open, string(_peer.id))) { struct_remove(_it.tree_open, string(_peer.id)); }
        return;
    }
    mt_send(_peer.id, { t: "tg", g: _d.g, x: _d[$ "x"], y: _d[$ "y"], ok: _granted });
}

function mt_items_tree_answer(_d) {
    var _it = mt_items_state();
    if (__mt_rt()[$ "dev_lose_tree"] == true) { __mt_rt().dev_lose_tree = undefined; return; }
    var _node = _it[$ "tree_node"];
    var _wait = _it[$ "tree_wait"] ?? "";
    _it.tree_wait = "";
    _it.tree_node = undefined;
    if (_d[$ "ok"] != true) { return; }
    // The same place, not the same grid: a world that arrived meanwhile replaces it.
    // Whoever is somewhere else by now gives the tree back.
    var _here = _wait != "" && _node != undefined && GRID != undefined && json_stringify(mt_sync_grid_ref(GRID)) == json_stringify(_d.g);
    _node = _here ? mt_items_node_now(_node) : undefined;
    if (_node == undefined) { mt_send(MT_TO_HOST, { t: "tq", g: _d.g, x: _d[$ "x"], y: _d[$ "y"], got: -1 }); return; }
    _it.tree_ok = _wait;
    // Told now, and once more after a lost connection.
    __mt_rt().tree_got = { t: "tq", g: _d.g, x: _d.x, y: _d.y, got: 1, day: CALENDAR.time };
    mt_send(MT_TO_HOST, __mt_rt().tree_got);
    try { mt_items_use(_node); } catch (_e) { mmapi_warn_rate_limited("mt_items_tree", MT_MOD, "could not shake the tree: " + string(_e)); }
    _it.tree_ok = "";
}

// The object that stands in this room now where `_node` stood (a change that
// arrived meanwhile replaces it), or undefined. One on a table is in the table's
// own small grid, which is replaced with the table.
function mt_items_node_now(_node) {
    var _grid = GRID;
    var _own = _node[$ "parent_grid"];
    var _table = _own == undefined ? undefined : _own[$ "parent_node"];
    if (_table != undefined) {
        var _now = mt_items_node_now(_table);
        _grid = _now == undefined ? undefined : _now[$ "child_grid"];
        if (_grid == undefined) { return undefined; }
    }
    var _ni = mt_sync_find_by_root(_grid, _node.top_left_x, _node.top_left_y);
    return _ni == undefined ? undefined : _grid.node_parent[_ni];
}

// Use an object as the player's own press does: the game's code reads the object's
// drawing instance as `self`, and without it stops halfway, with an empty window.
function mt_items_use(_node) {
    // (`instance_exists` says no for one that is off the screen; `with` still works.)
    var _r = _node[$ "renderer"];
    var _ran = false;
    var _done = undefined;
    if (_r != undefined) { with (_r) { _ran = true; _done = interact(_node); } }
    if (_ran) { return _done; }
    return interact(_node);
}

// Whether a storage window is up with everything in it.
function mt_items_menu_built() {
    var _menu = ANCHOR.get_menu(Menu.Storage);
    return _menu != undefined && _menu[$ "right_menu"] != undefined;
}

function mt_items_on_lock_answer(_granted, _by, _answered = "") {
    var _it = mt_items_state();
    var _key = _it.lock_wait;
    var _node = _it.lock_node;
    // An answer for a chest this player no longer waits for (it gave up, or
    // asked for another one): hand a grant back, ignore a refusal (X37).
    if (_answered != "" && _answered != _key) {
        if (_granted) { mt_send(MT_TO_HOST, { t: "kr", k: _answered }); }
        return;
    }
    _it.lock_wait = "";
    if (_key == "") {
        if (_granted && _answered != "") { mt_send(MT_TO_HOST, { t: "kr", k: _answered }); }
        return;
    }
    if (!_granted) { mt_ui_toast("In use by " + mt_peer_name(_by)); return; }
    // The player left the room while the host was asked: give the chest back
    // instead of opening it from afar (S5).
    if (GRID != _it.lock_grid) {
        if (mt_is_host()) { struct_remove(_it.locks, _key); }
        else { mt_send(MT_TO_HOST, { t: "kr", k: _key }); }
        return;
    }
    // The last holder's contents can have arrived before this answer, and they
    // replace the object: open the one that is in the room now, or whatever is
    // put into the old one is lost.
    _node = mt_items_node_now(_node);
    if (_node == undefined) {
        if (mt_is_host()) { struct_remove(_it.locks, _key); }
        else { mt_send(MT_TO_HOST, { t: "kr", k: _key }); }
        return;
    }
    _it.ok_key = _key;
    try {
        mt_items_use(_node);
    } catch (_e) {
        mmapi_warn_rate_limited("mt_items_open", MT_MOD, "could not open the chest: " + string(_e));
        // Do not keep the lock for a chest that never opened, nor an empty window.
        // A whole one gives the lock back when it closes.
        if (ANCHOR.get_menu(Menu.Storage) != undefined && !mt_items_menu_built()) { ANCHOR.get_menu(Menu.Storage).close(); }
        if (ANCHOR.get_menu(Menu.Storage) == undefined) {
            _it.held = "";
            if (mt_is_host()) { struct_remove(_it.locks, _key); }
            else { mt_send(MT_TO_HOST, { t: "kr", k: _key }); }
        }
    }
    _it.ok_key = "";
}

// Release the lock once the storage menu is gone and push the contents out right away.
function mt_items_check_release() {
    var _it = mt_items_state();
    if (_it.held == "" || ANCHOR.get_menu(Menu.Storage) != undefined) { return; }
    var _key = _it.held;
    var _node = _it.held_node;
    _it.held = "";
    _it.held_node = undefined;
    try {
        if (_node != undefined) { _node = mt_sync_room_node(_node); }     // the table it stands on
        if (_node != undefined && mt_sync_node_in_grid(GRID, _node)) {
            var _s = mt_sync_state();
            var _k = string(_node.top_left_x) + ":" + string(_node.top_left_y);
            struct_remove(_s.sig_frame, _k);
            mt_sync_check_signature(_s, GRID, _node, _k, __mt_rt().frame);
        }
    } catch (_e) {}
    if (mt_is_host()) { struct_remove(_it.locks, _key); }
    else { mt_send(MT_TO_HOST, { t: "kr", k: _key }); }
}

// The contents of `_node` if this player has that chest open: its menu works on
// them, and goes on doing so when the chest is replaced by a newer version
// (somebody crafted from it, which needs no lock).
function mt_items_open_inventory(_node) {
    var _it = mt_items_state();
    if (_it.held == "" || _it.held_node != _node || ANCHOR.get_menu(Menu.Storage) == undefined) { return undefined; }
    return _node[$ "inventory"];
}

// The chest just replaced gets the contents the open menu shows, brought up to
// date. Otherwise the menu would move items in a chest that is gone, and closing
// it would tell everybody that the chest is empty.
// The same for a chest on the table `_table`.
function mt_items_open_on_table(_table) {
    var _it = mt_items_state();
    if (_it.held == "" || _it.held_node == undefined || _it.held_node == _table || ANCHOR.get_menu(Menu.Storage) == undefined) { return undefined; }
    if (mt_sync_room_node(_it.held_node) != _table || _it.held_node.parent_grid != _table.child_grid) { return undefined; }
    return { x: _it.held_node.top_left_x, y: _it.held_node.top_left_y, inv: _it.held_node[$ "inventory"] };
}

function mt_items_reattach_on_table(_grid, _d, _open) {
    var _ni = mt_sync_find_by_root(_grid, _d.x, _d.y);
    if (_ni == undefined || _open.inv == undefined) { return; }
    var _on = _grid.node_parent[_ni][$ "child_grid"];
    if (_on == undefined) { return; }
    var _ci = mt_sync_find_by_root(_on, _open.x, _open.y);
    if (_ci == undefined) { return; }
    var _node = _on.node_parent[_ci];
    if (_node[$ "inventory"] == undefined || _node.inventory.size() != _open.inv.size()) { return; }
    _open.inv.deserialize(_node.inventory.serialize());
    mt_items_menu_onto(_node, _open.inv);
}

function mt_items_reattach(_grid, _d, _inv) {
    var _ni = mt_sync_find_by_root(_grid, _d.x, _d.y);
    var _iv = _d[$ "iv"];
    if (_ni == undefined || !is_array(_iv) || array_length(_iv) != 1 || array_length(_iv[0]) != _inv.size()) { return; }
    var _node = _grid.node_parent[_ni];
    if (_node[$ "inventory"] == undefined) { return; }
    _inv.deserialize(_iv[0]);
    mt_items_menu_onto(_node, _inv);
}

// Somebody took the chest away that this player has open (or the table under it).
// Whether it was that very chest.
function mt_items_close_gone(_node) {
    var _it = mt_items_state();
    if (_it.held == "" || _it.held_node == undefined) { return false; }
    var _this = _it.held_node == _node;
    if (!_this && mt_sync_room_node(_it.held_node) != _node) { return false; }
    var _menu = ANCHOR.get_menu(Menu.Storage);
    if (_menu != undefined) { _menu.close(); }
    return _this;
}

// `_iv` fell out of the chest where it was broken. What this player had put in or taken
// out by then was not known there: the one comes back, the other lies there already.
function mt_items_rescue(_node, _iv) {
    if (_node[$ "inventory"] == undefined || !is_array(_iv) || array_length(_iv) != 1 || !is_array(_iv[0])) { return; }
    var _fell = {};
    for (var _i = 0; _i < array_length(_iv[0]); _i++) {
        var _f = _iv[0][_i];
        if (!is_struct(_f) || !is_struct(_f[$ "item"]) || !is_numeric(_f[$ "count"])) { continue; }
        var _fk = json_stringify(_f.item);
        _fell[$ _fk] = (_fell[$ _fk] ?? 0) + _f.count;
    }
    var _mine = json_parse(json_stringify(mt_sync_object_data(_node))).iv[0];
    for (var _j = 0; _j < array_length(_mine); _j++) {
        if (!is_struct(_mine[_j][$ "item"])) { continue; }
        var _key = json_stringify(_mine[_j].item);
        var _there = min(_mine[_j].count, _fell[$ _key] ?? 0);
        if (_there > 0) { _fell[$ _key] -= _there; }
        if (_mine[_j].count > _there) { ARI.give_item(_node.inventory.slot(_j).item, _mine[_j].count - _there, false, false, false); }
    }
    for (var _b = 0; _b < ARI.inventory.size(); _b++) {
        var _slot = ARI.inventory.slot(_b);
        if (_slot.item == undefined) { continue; }
        var _have = _slot.item.serialize();
        mt_photo_pack_item(_have);
        _have = json_stringify(_have);
        var _twice = min(_slot.count, _fell[$ _have] ?? 0);
        if (_twice > 0) { _fell[$ _have] -= _twice; _slot.remove(_twice); }
    }
}

// The open storage menu goes on with this chest.
function mt_items_menu_onto(_node, _inv) {
    _node.inventory = _inv;
    mt_items_state().held_node = _node;
    var _menu = ANCHOR.get_menu(Menu.Storage);
    // For the chest's icon and its "use in crafting" switch.
    if (_menu[$ "node"] != undefined) { _menu.node = _node; }
    if (_menu[$ "factory_node"] != undefined) { _menu.factory_node = _node; }      // an apiary or the like
    var _banner = _menu[$ "left_banner"];
    if (is_struct(_banner) && _banner[$ "node"] != undefined) { _banner.node = _node; }
}

// A player left: their locks are released.
function mt_items_on_leave(_id) {
    var _it = __mt_rt()[$ "items"];
    if (_it == undefined || !mt_is_host()) { return; }
    try { mt_items_tree_reopen(_id); } catch (_et) { mmapi_warn_rate_limited("mt_items_tree", MT_MOD, "could not make the tree ready again: " + string(_et)); }
    var _names = struct_get_names(_it.locks);
    for (var _i = 0; _i < array_length(_names); _i++) {
        if (_it.locks[$ _names[_i]] == _id) { struct_remove(_it.locks, _names[_i]); }
    }
    if (array_length(__mt_rt().peer_ids) == 0) {
        mt_items_give_back();
        _it.company = false;
        // A chest the host still has open is locked again when somebody joins.
        if (_it.held != "") {
            _it.solo_node = _it.held_node;
            _it.held = "";
            _it.held_node = undefined;
        }
        _it.locks = {};
    }
}

// Host, when the first other player arrives: what already lies in this room
// was dropped while nobody was here to be told, so announce it now. (Items in
// the other rooms are found by mt_items_adopt_lost.)
function mt_items_tag_loose() {
    var _it = mt_items_state();
    if (!mt_is_host() || !mt_items_active() || GRID.location_id == LocationId.Dungeon) { return; }
    var _all = mt_items_all();
    for (var _i = 0; _i < array_length(_all); _i++) {
        if (_it.by_inst[$ string(_all[_i].id)] == undefined && _all[_i].kill_timer == -1) { mt_items_tag(_all[_i]); }
    }
}

// A farmhand: what came back with a room and is no copy of something the others have
// (the copies are gone by now) lies there in this game only. For everyone from now on.
function mt_items_tag_orphans() {
    var _it = mt_items_state();
    if (mt_is_host() || !mt_items_active() || !mt_sync_grid_shared(GRID) || GRID.location_id == LocationId.Dungeon) { return; }
    var _born = _it[$ "born"] ?? [];
    var _all = mt_items_all();
    for (var _i = 0; _i < array_length(_all); _i++) {
        if (_it.by_inst[$ string(_all[_i].id)] != undefined || _all[_i].kill_timer != -1) { continue; }
        var _new = false;
        for (var _j = 0; _j < array_length(_born); _j++) { if (_born[_j].inst == _all[_i]) { _new = true; } }
        if (!_new) { mt_items_tag(_all[_i]); }
    }
}

// Host: a chest opened before anybody joined was never locked, and a newcomer
// could open it too: the host would then be moving items in a copy that is gone.
function mt_items_lock_open_chest() {
    var _it = mt_items_state();
    if (!mt_is_host() || _it.held != "" || _it.lock_wait != "" || !mt_sync_grid_shared(GRID)) { return; }
    var _node = _it[$ "solo_node"];     // the menu itself does not say, for the bin
    _it.solo_node = undefined;
    if (_node == undefined || ANCHOR.get_menu(Menu.Storage) == undefined) { return; }
    var _key = mt_items_chest_key(_node);
    if (_it.locks[$ _key] != undefined) { return; }
    _it.locks[$ _key] = __mt_rt().self_id;
    _it.held = _key;
    _it.held_node = _node;
}

// --- plumbing -----------------------------------------------------------------------------------

// True once, when a scene has just ended.
function mt_items_scene_edge(_cut) {
    var _it = mt_items_state();
    var _edge = _it.was_cut && !_cut;
    _it.was_cut = _cut;
    return _edge;
}

// The game keeps loose items when a room is left and puts them back, untagged,
// on entry; the host's list restores the tagged copy. Destroy an untagged
// item that sits where a tagged one of the same kind lies (within 32 px: the
// announced spot is where the drop began, the game keeps where it landed): that is the
// game's duplicate of it.
function mt_items_drop_untagged_twins() {
    var _it = mt_items_state();
    var _all = mt_items_all();
    var _tagged = [];
    var _loose = [];
    for (var _k = 0; _k < array_length(_all); _k++) {
        array_push(_it.by_inst[$ string(_all[_k].id)] == undefined ? _loose : _tagged, _all[_k]);
    }
    for (var _i = 0; _i < array_length(_loose); _i++) {
        var _a = _loose[_i];
        for (var _j = 0; _j < array_length(_tagged); _j++) {
            var _b = _tagged[_j];
            if (point_distance(_a.x, _a.y, _b.x, _b.y) < 32 && _a.item_id == _b.item_id) {
                _a.picked_up = true;
                instance_destroy(_a);
                break;
            }
        }
    }
}

// --- items parked in empty rooms (TODO 1b) ---------------------------------------------------
// The game parks items made in a room nobody stands in (eggs in the coop, pet
// gifts, scene items, broken objects' drops) in that grid's `lost_items` and
// creates them when its own player walks in. Those lists exist only in the
// game that made them, so the host turns its shared rooms' entries into
// tracked items: whoever enters first finds them, and the host decides who
// gets one. The game also parks the room's loose items there when its player
// leaves; an entry lying where a live tracked item of the same kind lies is
// that copy and is dropped, not tracked twice.

function mt_items_meta_item_id(_d) {
    try { return deserialize_live_item(_d.items[0]).item_id; } catch (_e) { return undefined; }
}

function mt_items_seg_dist(_px, _py, _ax, _ay, _bx, _by) {
    var _dx = _bx - _ax;
    var _dy = _by - _ay;
    var _len = _dx * _dx + _dy * _dy;
    var _u = _len <= 0 ? 0 : clamp(((_px - _ax) * _dx + (_py - _ay) * _dy) / _len, 0, 1);
    return point_distance(_px, _py, _ax + _u * _dx, _ay + _u * _dy);
}

// The live tracked item in grid `_ref` that entry `_e` is the game's copy of.
function mt_items_live_match(_ref, _e, _used, _names) {
    var _it = mt_items_state();
    var _iid = _e.items.first().item_id;
    for (var _i = 0; _i < array_length(_names); _i++) {
        var _gid = _names[_i];
        if (_used[$ _gid] != undefined || _it.live[$ _gid] != true) { continue; }
        var _d = _it.meta[$ _gid];
        if (!is_array(_d.g) || _d.g[0] != _ref[0] || _d.g[1] != _ref[1]) { continue; }
        // Anywhere on its flight from where it was dropped to where it lands
        // (the game parks it where it is, even mid-air).
        var _near = mt_items_seg_dist(_e.x, _e.y, _d.x, _d.y, _d.fx, _d.fy) < 8;
        if (_near && mt_items_meta_item_id(_d) == _iid) { return _gid; }
    }
    return undefined;
}

function mt_items_adopt_grid(_grid) {
    if (_grid == undefined || _grid == GRID || _grid.location_id == LocationId.Dungeon || !mt_sync_grid_shared(_grid)) { return; }
    var _lost = _grid[$ "lost_items"];
    if (_lost == undefined || _lost.count() == 0) { return; }
    var _it = mt_items_state();
    var _ref = mt_sync_grid_ref(_grid);
    var _used = {};
    var _known = struct_get_names(_it.meta);    // before this room's own are added
    for (var _k = 0; _k < _lost.count(); _k++) {
        var _e = _lost.get(_k);
        if (_e.items.count() == 0) { continue; }
        var _twin = mt_items_live_match(_ref, _e, _used, _known);
        if (_twin != undefined) { _used[$ _twin] = true; continue; }
        // One dropped item holds at most a full stack (the game stops for more).
        var _full = max(1, _e.items.first().prototype.max_stack);
        for (var _from = 0; _from < _e.items.count(); _from += _full) {
            var _items = [];
            for (var _j = _from; _j < min(_from + _full, _e.items.count()); _j++) { var _se2 = _e.items.get(_j).serialize(); mt_photo_pack_item(_se2); array_push(_items, _se2); }
            _it.counter += 1;
            var _gid = string(__mt_rt().self_id) + "-" + string(_it.sess) + "-" + string(_it.counter);
            // Beside each other: two in one place count as copies of one.
            var _ex = _e.x + 2 * (_from div _full);
            var _msg = { t: "id", gid: _gid, g: _ref, x: _ex, y: _e.y, fx: _ex, fy: _e.y, items: _items };
            _it.live[$ _gid] = true;
            _it.meta[$ _gid] = _msg;
            _used[$ _gid] = true;   // a neighbour made with it is no copy of it
            _it.dbg_adopted = (_it[$ "dbg_adopted"] ?? 0) + 1;
            mt_send(MT_TO_ALL, _msg);
        }
    }
    _lost.clear();
}

function mt_items_adopt_lost() {
    if (!mt_is_host() || GRIDS == undefined) { return; }
    for (var _i = 0; _i < LocationId.LEN; _i++) { mt_items_adopt_grid(GRIDS[_i]); }
    if (DYNAMIC_GRIDS != undefined) {
        for (var _d = 0; _d < DYNAMIC_GRIDS.count(); _d++) { mt_items_adopt_grid(DYNAMIC_GRIDS.get(_d)); }
    }
}

// Host, at day end: tracked items nobody took that have no instance here go
// back into their room's `lost_items`, where the game keeps (and saves) them
// overnight. The next day they are tracked again.
function mt_items_park_untaken() {
    // Only a host fills `meta`; it may have stopped being one just now.
    var _it = mt_items_state();
    var _put = [];
    var _names = struct_get_names(_it.meta);
    for (var _i = 0; _i < array_length(_names); _i++) {
        var _gid = _names[_i];
        if (_it.live[$ _gid] != true || mt_items_find(_gid) != undefined) { continue; }
        try {
            var _d = _it.meta[$ _gid];
            var _grid = mt_sync_find_grid(_d.g);
            if (_grid == undefined || _grid.location_id == LocationId.Dungeon) { continue; }
            var _list = List();
            for (var _j = 0; _j < array_length(_d.items); _j++) { _list.push(deserialize_live_item(_d.items[_j])); }
            var _e = { x: _d.fx, y: _d.fy, items: _list };
            // The game already parked its own copy of it (its player left the
            // room less than a second ago, before mt_items_adopt_lost): that
            // copy lies exactly where the item was. Not "near": tonight's new
            // egg from the same hen lands within 16 px of yesterday's, and
            // must not stand in for it (it did one night in three).
            var _dup = false;
            for (var _k = 0; _k < _grid.lost_items.count(); _k++) {
                var _o = _grid.lost_items.get(_k);
                if (_o.items.count() > 0 && _o.items.first().item_id == _list.first().item_id
                    && point_distance(_o.x, _o.y, _e.x, _e.y) < 1) { _dup = true; break; }
            }
            if (!_dup) { _grid.lost_items.push(_e); array_push(_put, { grid: _grid, e: _e }); }
        } catch (_e2) {
            mmapi_warn_rate_limited("mt_items_park", MT_MOD, "could not keep an item overnight: " + string(_e2));
        }
    }
    return _put;
}

// The game clears loose items at day end: forget them too, or the next room
// entry would restore yesterday's items from the host's list. Items still
// lying in rooms nobody stands in are parked first, so the night keeps them.
function mt_items_on_new_day() {
    try { mt_items_park_untaken(); }
    catch (_e) { mmapi_warn_rate_limited("mt_items_park_all", MT_MOD, "could not keep items overnight: " + string(_e)); }
    var _it = mt_items_state();
    _it.room_seen = undefined;      // `live` goes: nothing may pass for taken
    _it.live = {};
    _it.meta = {};
    _it.tracked = {};
    _it.by_inst = {};
}

// True once when the local player has just entered another room.
function mt_items_room_edge() {
    var _it = mt_items_state();
    var _last = _it[$ "last_grid"];
    _it.last_grid = GRID;
    return _last != undefined && GRID != undefined && _last != GRID;
}

// A farmhand cut off from the farm: what lies on the ground is still there for
// the others, and would come back with the next snapshot. It is not picked up
// (the game's own waiting time of an item is held), except what the farmhand
// dropped itself since.
function mt_items_hold_cut_off() {
    if (!mt_sync_cut_off(false)) { return; }
    var _it = mt_items_state();
    if (_it[$ "cut_own"] == undefined) { _it.cut_own = {}; _it.cut_seen = {}; }
    var _drops = _it[$ "cut_drops"] ?? [];
    _it.cut_drops = [];
    var _all = mt_items_all();
    for (var _i = 0; _i < array_length(_all); _i++) {
        var _inst = _all[_i];
        var _id = string(_inst.id);
        if (_it.cut_seen[$ _id] == undefined) {
            _it.cut_seen[$ _id] = true;
            for (var _d = 0; _d < array_length(_drops); _d++) {
                if (point_distance(_inst.x, _inst.y, _drops[_d].x, _drops[_d].y) < 48) { _it.cut_own[$ _id] = true; }
            }
        }
        if (_it.cut_own[$ _id] == undefined) { _inst.wait_time = min(_inst.wait_time, -2); }
    }
}

function mt_items_tick() {
    try { mt_items_after_save(); }
    catch (_eas) { mmapi_warn_rate_limited("mt_items_after_save", MT_MOD, "could not tidy up after a save: " + string(_eas)); }
    // Also with nobody else here: they may have handed in before they left.
    if (__mt_rt().frame % 60 == 41 && (!mt_farm_is_farmhand() || mt_sync_state().adopted)) {
        try { mt_items_quest_boxes(true); }
        catch (_eb) { mmapi_warn_rate_limited("mt_quest_boxes", MT_MOD, "could not look after the quest boxes: " + string(_eb)); }
    }
    if (!mt_night_active()) { return; }
    var _st = mt_items_state();
    if (_st[$ "company"] != true) {
        _st.company = true;
        try { mt_items_tag_loose(); mt_items_lock_open_chest(); }
        catch (_e0) { mmapi_warn_rate_limited("mt_items_company", MT_MOD, "could not share what was here before: " + string(_e0)); }
    }
    if (_st[$ "cut_drops"] != undefined && !mt_net_silent()) {
        // The line is back: everybody knows of those drops now.
        struct_remove(_st, "cut_drops");
        struct_remove(_st, "cut_own");
        struct_remove(_st, "cut_seen");
    }
    try { mt_items_note_room(); }
    catch (_e7) { mmapi_warn_rate_limited("mt_items_room", MT_MOD, "could not follow the room's items: " + string(_e7)); }
    try { mt_items_tag_new(); mt_items_tag_born(); }
    catch (_e1) { mmapi_warn_rate_limited("mt_items_tag", MT_MOD, "items tag failed: " + string(_e1)); }
    try { mt_items_scan_pickups(); }
    catch (_e2) { mmapi_warn_rate_limited("mt_items_scan", MT_MOD, "items scan failed: " + string(_e2)); }
    // The game re-creates its own untagged copies only when a room is entered
    // or a scene ends, so twins are only looked for for a few seconds after
    // that (N13): an untagged drop the game makes later is never mistaken for one.
    var _frame = __mt_rt().frame;
    if (_frame % 60 == 23) {
        try { mt_items_adopt_lost(); }
        catch (_e6) { mmapi_warn_rate_limited("mt_items_adopt", MT_MOD, "could not track parked items: " + string(_e6)); }
    }
    if (_frame <= (mt_items_state()[$ "twin_until"] ?? -1) && _frame % 20 == 0) {
        try { mt_items_drop_untagged_twins(); }
        catch (_e5) { mmapi_warn_rate_limited("mt_items_twins", MT_MOD, "item twin check failed: " + string(_e5)); }
    }
    if (_frame == mt_items_state()[$ "twin_until"]) {
        try { mt_items_tag_orphans(); }
        catch (_e8) { mmapi_warn_rate_limited("mt_items_orphans", MT_MOD, "could not share the items of this room: " + string(_e8)); }
    }
    var _cut = has_flag(PAUSE_STATUS, PauseStatus.CUTSCENE);
    var _entered = mt_items_room_edge();
    if (mt_items_scene_edge(_cut) || _entered) {
        mt_items_state().twin_until = _frame + 5 * 60;
        try {
            if (mt_is_host()) { mt_items_restore(__mt_rt().self_id); }
            else { mt_send(MT_TO_HOST, { t: "il", g: mt_sync_grid_ref(GRID) }); }
        } catch (_e4) { mmapi_warn_rate_limited("mt_items_restore", MT_MOD, "could not restore items: " + string(_e4)); }
    }
    var _wait = mt_items_state();
    if (_wait.lock_wait != "" && __mt_rt().frame - (_wait[$ "lock_frame"] ?? __mt_rt().frame) > 600) {
        // The host never answered: stop waiting, so the chests work again.
        _wait.lock_wait = "";
        mt_ui_toast("The host did not answer. Try again.");
    }
    if ((_wait[$ "tree_wait"] ?? "") != "" && __mt_rt().frame - (_wait[$ "tree_frame"] ?? __mt_rt().frame) > 600) { _wait.tree_wait = ""; _wait.tree_node = undefined; }
    try { mt_items_check_release(); }
    catch (_e3) { mmapi_warn_rate_limited("mt_items_release", MT_MOD, "chest release failed: " + string(_e3)); }
}

function mt_items_on_message(_peer, _t, _d) {
    var _it = mt_items_state();
    var _rt = __mt_rt();
    // Only the host grants, refuses and removes: the same words from anyone
    // else would duplicate or delete items (R6).
    if ((_t == "cg" || _t == "cd" || _t == "kg" || _t == "kd" || _t == "ix" || _t == "tg") && _peer.id != _rt.host_id) { return; }
    try {
        switch (_t) {
            case "id": mt_items_on_id(_peer, _d); break;
            case "ic": if (mt_is_host()) { mt_items_host_claim(_d.gid, _peer.id); } break;
            case "cg": mt_items_answer(_d.gid, true); break;
            case "cd": mt_items_answer(_d.gid, false); break;
            case "ix":
                if (_d.by != _rt.self_id) {
                    mt_items_remove(_d.gid);
                }
                break;
            case "kl":
                if (!mt_is_host()) { break; }
                var _holder = _it.locks[$ _d.k];
                mt_log("chest: lock request " + string(_d.k) + " from " + string(_peer.id) + ", holder " + string(_holder));
                if (_holder == undefined || _holder == _peer.id) {
                    _it.locks[$ _d.k] = _peer.id;
                    mt_send(_peer.id, { t: "kg", k: _d.k });
                } else {
                    mt_send(_peer.id, { t: "kd", k: _d.k, by: _holder });
                }
                break;
            case "tq": if (mt_is_host()) { mt_items_tree_request(_peer, _d); } break;
            case "tg": mt_items_tree_answer(_d); break;
            case "il": if (mt_is_host()) { mt_items_restore(_peer.id, _d[$ "g"]); } break;
            case "kg": mt_items_on_lock_answer(true, -1, is_string(_d[$ "k"]) ? _d.k : ""); break;
            case "kd": mt_items_on_lock_answer(false, _d[$ "by"] ?? -1, is_string(_d[$ "k"]) ? _d.k : ""); break;
            case "kr":
                mt_log("chest: release " + string(_d.k) + " from " + string(_peer.id));
                if (mt_is_host() && _it.locks[$ _d.k] == _peer.id) { struct_remove(_it.locks, _d.k); }
                break;
        }
    } catch (_e) {
        mmapi_warn_rate_limited("mt_items_msg", MT_MOD, "could not handle " + string(_t) + ": " + string(_e));
    }
}

function mt_items_dev_state() {
    var _it = mt_items_state();
    return { events: _it.dbg_events, tagged: _it.dbg_tagged, adopted: _it[$ "dbg_adopted"] ?? 0, active: mt_items_active(), tracked: array_length(struct_get_names(_it.tracked)), meta: array_length(struct_get_names(_it.meta)), g: GRID == undefined ? undefined : mt_sync_grid_ref(GRID), held: _it.held, locks: struct_get_names(_it.locks), menu: mt_items_menu_built(), pause: PAUSE_STATUS };
}
