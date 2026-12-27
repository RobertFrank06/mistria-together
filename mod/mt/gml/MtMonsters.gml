// Mistria Together - MtMonsters.gml: the same monsters in the same place.
// SPDX-License-Identifier: GPL-3.0-or-later
//
// Every numbered monster of a shared mine floor (MtMines.gml) is run by one
// player's game: its keeper. The keeper's game thinks for it as in solo, so it
// goes for the keeper, and sends where it stands (`mv`). In the other games its
// state machine rests and it is moved along. The keeper is the player nearest
// to it; hitting a monster makes it yours at once (`mo`), so it turns on you
// and its hurt and death play as the game wrote them. Damage is told to all
// (`mh`), a kill as before (`mk`).
// Kept by each game itself: the mimic (a chest until it wakes) and the rock
// stack (two monsters that hold each other).

#macro MT_MON_KEEP_FRAMES 90
#macro MT_MON_LOST_FRAMES 150

function mt_monsters_can_share(_inst) {
    return _inst.object_index != obj_monster_mimic && _inst.object_index != obj_monster_rock_stack;
}

// Players on this floor other than this one: [{ id, x, y }].
function mt_monsters_others() {
    var _rt = __mt_rt();
    var _loc = mt_location_key();
    var _out = [];
    for (var _i = 0; _i < array_length(_rt.peer_ids); _i++) {
        var _p = _rt.peers[$ string(_rt.peer_ids[_i])];
        if (_p == undefined || _p.loc != _loc) { continue; }
        var _seen = _p.inst != undefined && instance_exists(_p.inst);
        array_push(_out, { id: _p.id, x: _seen ? _p.inst.x : undefined, y: _seen ? _p.inst.y : undefined });
    }
    return _out;
}

function mt_monsters_rest_fn() { return false; }

// Another game thinks for it from now on.
function mt_monsters_rest(_e) {
    if (_e[$ "rest"] == true) { return; }
    var _in = _e.inst;
    // Back to its first state: leaving an attack takes the attack's own things away.
    _in.fsm.change_state_instant(0);
    _e.fn = { nt: _in.fsm.new_tick, st: _in.fsm.step, es: _in.fsm.end_step, ae: _in.fsm.anim_end };
    _in.fsm.new_tick = method(_in.fsm, mt_monsters_rest_fn);
    _in.fsm.step = method(_in.fsm, mt_monsters_rest_fn);
    _in.fsm.end_step = method(_in.fsm, mt_monsters_rest_fn);
    _in.fsm.anim_end = method(_in.fsm, mt_monsters_rest_fn);
    _e.spd = _in.image_speed;
    _in.image_speed = 0;
    _e.rest = true;
}

// This game thinks for it again.
function mt_monsters_wake(_e) {
    if (_e[$ "rest"] != true) { return; }
    _e.rest = false;
    _e.to = undefined;
    var _in = _e.inst;
    _in.fsm.new_tick = method(_in.fsm, _e.fn.nt);
    _in.fsm.step = method(_in.fsm, _e.fn.st);
    _in.fsm.end_step = method(_in.fsm, _e.fn.es);
    _in.fsm.anim_end = method(_in.fsm, _e.fn.ae);
    _in.image_speed = _e.spd;
    // Unless a blow is about to change it: start over from rest.
    if (_in.fsm.next_state == undefined) { _in.fsm.change_state_instant(0); }
}

function mt_monsters_take(_e, _i, _tell) {
    _e.ow = __mt_rt().self_id;
    _e.ep += 1;
    _e.since = __mt_rt().frame;
    mt_monsters_wake(_e);
    if (_tell) { mt_send(MT_TO_ALL, { t: "mo", f: mt_mines_state().mons_floor, i: _i, o: _e.ow, e: _e.ep }); }
}

// Whether what a player says about a monster is newer than what is known here.
function mt_monsters_newer(_e, _ep, _ow) {
    return _ep > _e.ep || (_ep == _e.ep && (_e.ow == -1 || _ow <= _e.ow));
}

function mt_monsters_tick() {
    var _m = mt_mines_state();
    var _rt = __mt_rt();
    if (_m.mons_floor < 0 || array_length(_m.mons) == 0 || !instance_exists(obj_ari)) { return; }
    if (GRID == undefined || GRID.location_id != LocationId.Dungeon || mt_mines_room() != _m.mons_floor) { return; }
    if (!mt_mines_here()) {
        // The session is over: they are this player's again.
        for (var _w = 0; _w < array_length(_m.mons); _w++) {
            if (!_m.mons[_w].gone && instance_exists(_m.mons[_w].inst)) { mt_monsters_wake(_m.mons[_w]); }
        }
        return;
    }
    var _others = mt_monsters_others();
    var _first = true;    // of the players here, this one has the lowest number
    for (var _o = 0; _o < array_length(_others); _o++) { if (_others[_o].id < _rt.self_id) { _first = false; } }
    var _due = _rt.frame % mt_config().send_interval == 0;
    var _list = [];
    for (var _i = 0; _i < array_length(_m.mons); _i++) {
        var _e = _m.mons[_i];
        if (_e.gone || !instance_exists(_e.inst)) { continue; }
        var _in = _e.inst;
        if (_e[$ "ep"] == undefined) {
            _e.ep = 0;
            _e.ow = -1;
            _e.since = _rt.frame;
            _e.hp = _in.hit_points;
            _e.share = mt_monsters_can_share(_in);
        }
        if (!_e.share) { continue; }
        // Hurt by this player (a blow, or poison that goes on).
        if (_in.hit_points < _e.hp) {
            if (array_length(_others) > 0) { mt_send(MT_TO_ALL, { t: "mh", f: _m.mons_floor, i: _i, d: _e.hp - _in.hit_points }); }
            _e.hp = _in.hit_points;
            if (_e.ow != _rt.self_id) { mt_monsters_take(_e, _i, true); }
        }
        _e.hp = _in.hit_points;
        if (_e.ow != _rt.self_id) {
            if (array_length(_others) == 0) { mt_monsters_take(_e, _i, false); }
            else if (_first && _rt.frame - _e.since > MT_MON_LOST_FRAMES) { mt_monsters_take(_e, _i, true); }
            else { mt_monsters_follow(_e); }
            continue;
        }
        if (array_length(_others) == 0 || _in.hit_points <= 0) { continue; }
        // Somebody else is clearly nearer: it is theirs.
        if (_due && _rt.frame - _e.since > MT_MON_KEEP_FRAMES) {
            var _near = point_distance(_in.x, _in.y, obj_ari.x, obj_ari.y) * 0.75 - 8;
            var _who = undefined;
            for (var _q = 0; _q < array_length(_others); _q++) {
                if (_others[_q].x == undefined) { continue; }
                var _dq = point_distance(_in.x, _in.y, _others[_q].x, _others[_q].y);
                if (_dq < _near) { _near = _dq; _who = _others[_q].id; }
            }
            if (_who != undefined) {
                _e.ow = _who;
                _e.ep += 1;
                _e.since = _rt.frame;
                mt_send(MT_TO_ALL, { t: "mo", f: _m.mons_floor, i: _i, o: _who, e: _e.ep });
                mt_monsters_follow(_e);
                continue;
            }
        }
        if (_due) {
            var _now = [_i, _e.ep, round(_in.x * 10) / 10, round(_in.y * 10) / 10, round(_in.z), asset_to_string(_in.sprite_index), floor(_in.image_index), round(_in.dir), real(_in.receiver.status), _in.hit_points];
            var _key = json_stringify(_now);
            if (_key != _e[$ "sent"] || _rt.frame - (_e[$ "sent_at"] ?? -1000) >= 30) {
                _e.sent = _key;
                _e.sent_at = _rt.frame;
                array_push(_list, _now);
            }
        }
    }
    if (array_length(_list) > 0) {
        for (var _s = 0; _s < array_length(_others); _s++) { mt_send(_others[_s].id, { t: "mv", f: _m.mons_floor, s: _rt.frame, l: _list }, true); }
    }
}

// Move a monster as its keeper's game says.
function mt_monsters_follow(_e) {
    mt_monsters_rest(_e);
    var _t = _e[$ "to"];
    var _in = _e.inst;
    _in.move.x = 0;
    _in.move.y = 0;
    _in.image_speed = 0;
    if (_t == undefined) { return; }
    var _far = point_distance(_in.x, _in.y, _t.x, _t.y) > 64;
    _in.x = _far ? _t.x : lerp(_in.x, _t.x, 0.35);
    _in.y = _far ? _t.y : lerp(_in.y, _t.y, 0.35);
    _in.z = _t.z;
    _in.dir = _t.d;
    if (_in.sprite_index != _t.spr) {
        _in.sprite_index = _t.spr;
        _in.shadow_caster.animation = shadow_get(_t.spr);
    }
    _in.image_index = _t.fr;
    _in.receiver.status = _t.st;
}

function mt_monsters_on_message(_peer, _t, _d) {
    var _m = mt_mines_state();
    if (_d[$ "f"] != _m.mons_floor || _m.mons_floor < 0) { return; }
    if (_t == "mv") {
        if (!is_array(_d[$ "l"]) || !is_numeric(_d[$ "s"])) { return; }
        for (var _k = 0; _k < min(200, array_length(_d.l)); _k++) {
            var _r = _d.l[_k];
            if (!is_array(_r) || array_length(_r) < 10) { continue; }
            var _e = mt_monsters_entry(_r[0]);
            if (_e == undefined || !mt_monsters_newer(_e, _r[1], _peer.id)) { continue; }
            var _new = _e.ow != _peer.id || _e.ep != _r[1];
            // Sent before what is already known (these messages can overtake each other).
            if (!_new && _d.s < (_e[$ "at"] ?? -1)) { continue; }
            var _spr = string_to_asset(_r[5]);
            if (_spr == undefined) { continue; }
            _e.at = _d.s;
            _e.ow = _peer.id;
            _e.ep = _r[1];
            _e.since = __mt_rt().frame;
            _e.to = { x: _r[2], y: _r[3], z: _r[4], spr: _spr, fr: _r[6], d: _r[7], st: _r[8] };
            // Its health when this player came: later blows are told one by one.
            if (_e[$ "met"] != true) {
                _e.met = true;
                if (_r[9] > 0 && _r[9] < _e.inst.hit_points) { _e.inst.hit_points = _r[9]; _e.hp = _r[9]; }
            }
        }
        return;
    }
    var _x = mt_monsters_entry(_d[$ "i"]);
    if (_x == undefined) { return; }
    if (_t == "mo" && is_numeric(_d[$ "o"]) && is_numeric(_d[$ "e"])) {
        // Dying here by this player's hand: the kill is told next.
        if (_x.inst.hit_points <= 0 || !mt_monsters_newer(_x, _d.e, _d.o)) { return; }
        _x.ow = _d.o;
        _x.ep = _d.e;
        _x.since = __mt_rt().frame;
        _x.at = -1;
        _x.met = true;
        if (_x.ow == __mt_rt().self_id) { mt_monsters_wake(_x); }
    }
    if (_t == "mh" && is_numeric(_d[$ "d"]) && _d.d > 0) {
        // Never to death: that comes as a kill, from who made it.
        if (_x.inst.hit_points <= 0) { return; }
        _x.inst.hit_points = max(1, _x.inst.hit_points - _d.d);
        _x.hp = _x.inst.hit_points;
        _x.met = true;
        try { spawn_damage_numbers(_x.inst, _x.inst.config.damage_number_offset, _d.d, DamageFlag.WEAK); } catch (_en) {}
    }
}

function mt_monsters_entry(_i) {
    var _m = mt_mines_state();
    if (!is_numeric(_i) || _i < 0 || _i >= array_length(_m.mons)) { return undefined; }
    var _e = _m.mons[_i];
    return (_e.gone || _e[$ "share"] != true || !instance_exists(_e.inst)) ? undefined : _e;
}
