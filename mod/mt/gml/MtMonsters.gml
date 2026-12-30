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
// The two stones of a rock stack always have the same keeper. A mimic is a chest
// until somebody opens or feeds it; it is that player's from then on.
// A monster that comes out of another (a sapling that splits) exists only in the
// keeper's game: it gets a number made of the other's, and the others make it when
// they first hear of it. What monsters throw is drawn for everyone, and hurts only
// in the game it was thrown in.

#macro MT_MON_KEEP_FRAMES 90
#macro MT_MON_LOST_FRAMES 150
#macro MT_MON_LATE 1000
#macro obj_mt_thrown object("obj_mt_thrown")

// The other stone of a rock stack, if both are there.
function mt_monsters_pair(_e) {
    if (_e.inst.object_index != obj_monster_rock_stack) { return undefined; }
    var _other = _e.inst.homie;
    if (_other == undefined || !instance_exists(_other)) { return undefined; }
    var _l = mt_mines_state().mons;
    for (var _i = 0; _i < array_length(_l); _i++) {
        if (_l[_i].inst == _other && !_l[_i].gone) { return _l[_i]; }
    }
    return undefined;
}

// May its keeper give it away now?
function mt_monsters_free(_e) {
    var _in = _e.inst;
    if (_in.object_index == obj_monster_mimic) { return _in.fsm.current_state_id() == MimicState.Idle && _in.fsm.next_state == undefined; }
    if (_in.object_index != obj_monster_rock_stack) { return true; }
    // The stack goes as one, decided by the stone below.
    var _p = mt_monsters_pair(_e);
    if (_p == undefined) { return _in.fsm.current_state_id() == RockStackState.Walk; }
    return _in.position == RockStackPosition.Bottom && _in.homie_attached && _in.fsm.current_state_id() == RockStackState.Idle;
}

// Players on this floor other than this one: [{ id, x, y, paused }].
function mt_monsters_others() {
    var _rt = __mt_rt();
    var _loc = mt_location_key();
    var _out = [];
    for (var _i = 0; _i < array_length(_rt.peer_ids); _i++) {
        var _p = _rt.peers[$ string(_rt.peer_ids[_i])];
        if (_p == undefined || _p.loc != _loc) { continue; }
        var _seen = _p.inst != undefined && instance_exists(_p.inst);
        array_push(_out, { id: _p.id, paused: _p[$ "state"] != undefined && _p.state[$ "pz"] == 1, x: _seen ? _p.inst.x : undefined, y: _seen ? _p.inst.y : undefined });
    }
    return _out;
}

function mt_monsters_rest_fn() { return false; }

// Another game thinks for it from now on.
function mt_monsters_rest(_e) {
    if (_e[$ "rest"] == true) { return; }
    var _in = _e.inst;
    // While paused the game holds the picture still and keeps its speed here. Give it back
    // first: a state that ends sets the speed itself (a spirit's teleport, which stops it).
    if (_in.image_speed_backup != undefined) {
        _in.image_speed = _in.image_speed_backup;
        _in.image_speed_backup = undefined;
    }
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
    var _in = _e.inst;
    var _stone = mt_monsters_stone(_e);
    _e.to = undefined;
    _in.fsm.new_tick = method(_in.fsm, _e.fn.nt);
    _in.fsm.step = method(_in.fsm, _e.fn.st);
    _in.fsm.end_step = method(_in.fsm, _e.fn.es);
    _in.fsm.anim_end = method(_in.fsm, _e.fn.ae);
    _in.image_speed = _e.spd;
    _in.image_speed_backup = undefined;
    if (_in.object_index == obj_monster_mimic) { mt_monsters_mimic_reach(_in, true); }
    var _start = _stone ? CatState.Petrified : 0;
    if (_in.object_index == obj_monster_rock_stack) {
        // It may have been in the air, out of sight.
        _in.image_alpha = 1;
        _in.mask_index = spr_monster_rock_stack_main_walk_south;
        if (_in.sprite_index == undefined) { _in.set_state_sprite(); }
        if (!_in.homie_attached || !_in.homie_valid()) {
            _start = RockStackState.Walk;
            _in.y_offset = 0;
            _in.shadow_scale = 1;
            if (_in.homie_valid() && !_in.can_land(_in.x, _in.y)) { _in.x = _in.homie.x; _in.y = _in.homie.y; }
        }
    }
    // Unless a blow is about to change it: start over from rest.
    if (_in.fsm.next_state == undefined) { _in.fsm.change_state_instant(_start); }
}

// A lava cat that is stone in the game that runs it.
function mt_monsters_stone(_e) {
    return _e.inst.object_index == obj_monster_cat && _e[$ "to"] != undefined && _e.to.q == CatState.Petrified;
}

// A mimic that another player woke cannot be opened or fed here.
function mt_monsters_mimic_reach(_in, _on) {
    if (!instance_exists(_in.interactable)) { return; }
    _in.interactable.x = _on ? _in.x : -10000;
    if (_in[$ "mt_mask"] == undefined) { _in.mt_mask = { m: _in.mask_index }; }
    _in.mask_index = _on ? _in.mt_mask.m : undefined;
}

function mt_monsters_take(_e, _tell, _alone = false) {
    _e.ow = __mt_rt().self_id;
    _e.ep += 1;
    _e.since = __mt_rt().frame;
    mt_monsters_wake(_e);
    if (_tell) { mt_monsters_tell_owner(_e); }
    if (_alone) { return; }
    var _p = mt_monsters_pair(_e);
    if (_p != undefined && _p[$ "ep"] != undefined && _p.ow != _e.ow) { mt_monsters_take(_p, _tell, true); }
}

function mt_monsters_tell_owner(_e) {
    mt_send(MT_TO_ALL, { t: "mo", f: mt_mines_state().mons_floor, i: _e.i, o: _e.ow, e: _e.ep });
}

function mt_monsters_give(_e, _who) {
    _e.ow = _who;
    _e.ep += 1;
    _e.since = __mt_rt().frame;
    mt_monsters_tell_owner(_e);
    mt_monsters_follow(_e);
}

// Number the monsters that came out of another one since the last tick.
function mt_monsters_find_late() {
    var _m = mt_mines_state();
    var _new = [];
    with (par_monster) {
        if (self[$ "mt_i"] != undefined) { continue; }
        array_push(_new, id);
    }
    for (var _k = 0; _k < array_length(_new); _k++) {
        var _in = _new[_k];
        var _known = undefined;
        var _from = undefined;
        var _best = 48;
        for (var _i = 0; _i < array_length(_m.mons); _i++) {
            var _e = _m.mons[_i];
            if (_e.inst == _in) { _known = _e; break; }
            if (!_e.gone || _e.i >= MT_MON_LATE || _e[$ "lx"] == undefined) { continue; }
            var _d = point_distance(_e.lx, _e.ly, _in.x, _in.y);
            if (_d < _best) { _best = _d; _from = _e; }
        }
        if (_known != undefined) { _in.mt_i = _known.i; continue; }
        _in.mt_i = -1;      // not one of the floor's: this game's own
        if (_from == undefined || (_from[$ "late"] ?? 0) >= MT_MON_LATE) { continue; }
        _from.late = (_from[$ "late"] ?? 0) + 1;
        _in.mt_i = (_from.i + 1) * MT_MON_LATE + _from.late - 1;
        array_push(_m.mons, { i: _in.mt_i, inst: _in, mid: _in.config.monster_id, gone: false });
    }
}

// Heard of one that came out of another in its keeper's game.
function mt_monsters_make_late(_r) {
    var _m = mt_mines_state();
    if (!is_numeric(_r[0]) || _r[0] < MT_MON_LATE || array_length(_r) < 12 || !is_numeric(_r[11])) { return undefined; }
    if (_r[11] < 0 || _r[11] >= MonsterId.LEN || _r[9] <= 0 || array_length(_m.mons) >= 500) { return undefined; }
    if (mt_mines_monster(_r[0]) != undefined || mt_mines_monster_is_dead(_m.mons_floor, _r[0])) { return undefined; }
    var _in = spawn_monster(_r[2], _r[3], _r[11]);
    _in.skip_destroy_logic = true;
    _in.mt_i = _r[0];
    var _e = { i: _r[0], inst: _in, mid: _r[11], gone: false };
    array_push(_m.mons, _e);
    mt_monsters_begin(_e);
    return _e;
}

function mt_monsters_begin(_e) {
    _e.ep = 0;
    _e.ow = -1;
    _e.since = __mt_rt().frame;
    _e.hp = _e.inst.hit_points;
    _e.share = true;
}

// Whether what a player says about a monster is newer than what is known here.
function mt_monsters_newer(_e, _ep, _ow) {
    return _ep > _e.ep || (_ep == _e.ep && (_e.ow == -1 || _ow <= _e.ow));
}

// The session is over: they are this player's again.
function mt_monsters_all_mine() {
    var _m = __mt_rt()[$ "mines"];
    if (_m == undefined) { return; }
    for (var _i = 0; _i < array_length(_m[$ "mons"] ?? []); _i++) {
        var _e = _m.mons[_i];
        if (_e.gone || !instance_exists(_e.inst) || _e[$ "rest"] != true) { continue; }
        mt_monsters_wake(_e);
        mt_monsters_begin(_e);
    }
    with (obj_mt_thrown) { instance_destroy(); }
    _m.thrown = undefined;
}

function mt_monsters_tick() {
    var _m = mt_mines_state();
    var _rt = __mt_rt();
    if (_m.mons_floor == undefined || !instance_exists(obj_ari)) { return; }
    if (GRID == undefined || GRID.location_id != LocationId.Dungeon || mt_mines_room() != _m.mons_floor) { return; }
    if (!mt_mines_here()) {
        mt_monsters_all_mine();
        return;
    }
    mt_monsters_find_late();
    var _others = mt_monsters_others();
    var _first = true;    // of the players here, this one has the lowest number
    for (var _o = 0; _o < array_length(_others); _o++) { if (_others[_o].id < _rt.self_id) { _first = false; } }
    var _due = _rt.frame % mt_config().send_interval == 0;
    var _paused = game_paused();
    var _list = [];
    for (var _i = 0; _i < array_length(_m.mons); _i++) {
        var _e = _m.mons[_i];
        if (_e.gone || !instance_exists(_e.inst)) { continue; }
        var _in = _e.inst;
        if (_e[$ "ep"] == undefined) {
            mt_monsters_begin(_e);
            // It came out of one this game thinks for.
            if (_e.i >= MT_MON_LATE) { mt_monsters_take(_e, false); }
        }
        if (_in.object_index == obj_monster_mimic) { _e.fading = _e[$ "rest"] != true && _in.fsm.current_state_id() == MimicState.Fade; }
        _e.lx = _in.x;
        _e.ly = _in.y;
        // Hurt by this player (a blow, or poison that goes on).
        if (_in.hit_points < _e.hp) {
            if (array_length(_others) > 0) { mt_send(MT_TO_ALL, { t: "mh", f: _m.mons_floor, i: _e.i, d: _e.hp - _in.hit_points }); }
            _e.hp = _in.hit_points;
            if (_e.ow != _rt.self_id) { mt_monsters_take(_e, true); }
        }
        // A mimic this player opened or fed.
        if (_e[$ "rest"] == true && _in.object_index == obj_monster_mimic && _in.fsm.next_state != undefined) { mt_monsters_take(_e, true); }
        // A lava cat this player turned to stone (water, light), unless it is.
        if (_e[$ "rest"] == true && _in.object_index == obj_monster_cat && _in.fsm.next_state != undefined) {
            if (mt_monsters_stone(_e)) { _in.fsm.next_state = undefined; }
            else { mt_monsters_take(_e, true); }
        }
        _e.hp = _in.hit_points;
        if (_e.ow != _rt.self_id) {
            if (array_length(_others) == 0) { mt_monsters_take(_e, false); }
            else if (_first && _rt.frame - _e.since > MT_MON_LOST_FRAMES) { mt_monsters_take(_e, true); }
            else { mt_monsters_follow(_e); }
            continue;
        }
        if (array_length(_others) == 0 || _in.hit_points <= 0) { continue; }
        // Somebody else is clearly nearer: it is theirs.
        // Or this player is in a menu, where nothing moves: any other player's.
        if (_due && (_paused ? !mt_monsters_busy(_e) : _rt.frame - _e.since > MT_MON_KEEP_FRAMES && mt_monsters_free(_e))) {
            var _near = _paused ? 100000 : point_distance(_in.x, _in.y, obj_ari.x, obj_ari.y) * 0.75 - 8;
            var _who = undefined;
            for (var _q = 0; _q < array_length(_others); _q++) {
                if (_others[_q].x == undefined || _others[_q].paused) { continue; }
                var _dq = point_distance(_in.x, _in.y, _others[_q].x, _others[_q].y);
                if (_dq < _near) { _near = _dq; _who = _others[_q].id; }
            }
            if (_who != undefined) {
                var _pg = mt_monsters_pair(_e);
                mt_monsters_give(_e, _who);
                if (_pg != undefined && _pg[$ "ep"] != undefined) { mt_monsters_give(_pg, _who); }
                continue;
            }
        }
        if (_due) {
            var _now = [_e.i, _e.ep, round(_in.x * 10) / 10, round(_in.y * 10) / 10, round(_in.z), _in.sprite_index == undefined ? "" : asset_to_string(_in.sprite_index), floor(_in.image_index), round(_in.dir), real(_in.receiver.status), _in.hit_points];
            var _stack = _in.object_index == obj_monster_rock_stack;
            if (_stack || _e.i >= MT_MON_LATE || _in.object_index == obj_monster_mimic || _in.object_index == obj_monster_cat) {
                array_push(_now, _in.fsm.current_state_id(), _e.mid);
                if (_in.object_index == obj_monster_cat) { array_push(_now, _in.column); }     // how much of it is stone
                if (_stack) { array_push(_now, [_in.image_alpha, _in.y_offset, _in.homie_attached ? 1 : 0, _in.position, _in.shadow_scale]); }
            }
            var _key = json_stringify(_now);
            if (_key != _e[$ "sent"] || _rt.frame - (_e[$ "sent_at"] ?? -1000) >= 30) {
                _e.sent = _key;
                _e.sent_at = _rt.frame;
                array_push(_list, _now);
            }
        }
    }
    var _thrown = _due && array_length(_others) > 0 ? mt_monsters_thrown() : [];
    // An empty list a few times more: one may get lost.
    _m.thrown_end = array_length(_thrown) > 0 ? 4 : max(0, (_m[$ "thrown_end"] ?? 0) - (_due ? 1 : 0));
    if (array_length(_list) > 0 || (_due && _m.thrown_end > 0)) {
        var _msg = { t: "mv", f: _m.mons_floor, s: _rt.frame, l: _list };
        if (_m.thrown_end > 0) { _msg.p = _thrown; }
        for (var _s = 0; _s < array_length(_others); _s++) { mt_send(_others[_s].id, _msg, true); }
    }
    mt_monsters_thrown_step();
}

// --- What monsters throw ---------------------------------------------------------

// What flies or lies on this game's floor, thrown back by the player included.
function mt_monsters_thrown() {
    var _kinds = [obj_monster_spirit_projectile, obj_monster_clod_projectile, obj_monster_clod_bomb, obj_monster_enchantern_projectile,
        obj_monster_bat_sonic_attack, obj_mimic_attack, obj_hot_patch, obj_sticky_patch];
    var _m = mt_mines_state();
    var _out = [];
    for (var _k = 0; _k < array_length(_kinds); _k++) {
        var _n = min(40, instance_number(_kinds[_k]));
        for (var _i = 0; _i < _n; _i++) {
            var _in = instance_find(_kinds[_k], _i);
            if (_in.sprite_index == undefined) { continue; }
            if (_in[$ "mt_n"] == undefined) { _m.thrown_n = (_m[$ "thrown_n"] ?? 0) + 1; _in.mt_n = _m.thrown_n; }
            array_push(_out, [_in.mt_n, round(_in.x * 10) / 10, round((_in.y + (_in[$ "draw_y_offset"] ?? 0)) * 10) / 10, asset_to_string(_in.sprite_index),
                floor(_in.image_index), round(_in.image_angle), round(_in.depth), _k == 4 ? 1 : round(_in.image_alpha * 100) / 100]);
        }
    }
    return _out;
}

function mt_monsters_thrown_heard(_peer, _s, _l) {
    var _m = mt_mines_state();
    if (_m[$ "thrown"] == undefined) { _m.thrown = {}; _m.thrown_at = {}; }
    var _pk = string(_peer.id);
    if (_s < (_m.thrown_at[$ _pk] ?? -1) && _m.thrown_at[$ _pk] - _s < 600) { return; }
    _m.thrown_at[$ _pk] = _s;
    var _now = __mt_rt().frame;
    for (var _i = 0; _i < min(100, array_length(_l)); _i++) {
        var _r = _l[_i];
        if (!is_array(_r) || array_length(_r) < 8 || !is_numeric(_r[1]) || !is_numeric(_r[2]) || !is_numeric(_r[6]) || !is_numeric(_r[7])) { continue; }
        var _spr = string_to_asset(_r[3]);
        if (_spr == undefined) { continue; }
        var _key = _pk + ":" + string(_r[0]);
        var _t = _m.thrown[$ _key];
        if (_t == undefined || !instance_exists(_t.inst)) {
            _t = { inst: instance_create_depth(_r[1], _r[2], _r[6], obj_mt_thrown) };
            _m.thrown[$ _key] = _t;
        }
        _t.x = _r[1];
        _t.y = _r[2];
        _t.seen = _now;
        _t.s = _s;
        _t.peer = _pk;
        _t.inst.sprite_index = _spr;
        _t.inst.image_index = _r[4];
        _t.inst.image_angle = _r[5];
        _t.inst.depth = _r[6];
        _t.inst.image_alpha = _r[7];
    }
}

// Each tick: glide to where it was last seen, and gone with the first list without it.
function mt_monsters_thrown_step() {
    var _m = mt_mines_state();
    if (_m[$ "thrown"] == undefined) { return; }
    var _keys = struct_get_names(_m.thrown);
    for (var _i = 0; _i < array_length(_keys); _i++) {
        var _t = _m.thrown[$ _keys[_i]];
        var _there = instance_exists(_t.inst);
        if (!_there || _t.s != _m.thrown_at[$ _t.peer] || __mt_rt().frame - _t.seen > 40) {
            if (_there) { instance_destroy(_t.inst); }
            struct_remove(_m.thrown, _keys[_i]);
            continue;
        }
        _t.inst.x = lerp(_t.inst.x, _t.x, 0.4);
        _t.inst.y = lerp(_t.inst.y, _t.y, 0.4);
    }
}

object_create(
    "obj_mt_thrown",
    undefined,
    {
        sprite_index: undefined,
        create: function() { self.image_speed = 0; },
    }
);

// Move a monster as its keeper's game says.
function mt_monsters_follow(_e) {
    mt_monsters_rest(_e);
    var _t = _e[$ "to"];
    var _in = _e.inst;
    _in.move.x = 0;
    _in.move.y = 0;
    _in.image_speed = 0;
    // Over a gap: only the game that runs it knows whether it flies or fell.
    _in.insta_kill_timer = 0;
    if (_t == undefined) { return; }
    if (_in.object_index == obj_monster_cat) {
        _in.column = is_numeric(_t.k) ? _t.k : undefined;
        if (mt_monsters_stone(_e)) { _in.light_damage = 0; }
    }
    var _far = point_distance(_in.x, _in.y, _t.x, _t.y) > 64;
    _in.x = _far ? _t.x : lerp(_in.x, _t.x, 0.35);
    _in.y = _far ? _t.y : lerp(_in.y, _t.y, 0.35);
    _in.z = _t.z;
    _in.dir = _t.d;
    if (_in.sprite_index != _t.spr) {
        _in.sprite_index = _t.spr;
        _in.shadow_caster.animation = _t.spr == undefined ? undefined : shadow_get(_t.spr);
    }
    if (_in.object_index == obj_monster_mimic) { mt_monsters_mimic_reach(_in, _t.q == MimicState.Idle); }
    if (is_array(_t.k)) {
        _in.image_alpha = _t.k[0];
        _in.y_offset = _t.k[1];
        _in.homie_attached = _t.k[2] == 1;
        _in.position = _t.k[3];
        _in.shadow_scale = _t.k[4];
        // Nothing to hit while it is up in the air.
        if (_t.spr == undefined || _t.z < -20) { _in.receiver.current_iframes = max(2, _in.receiver.current_iframes); }
    }
    _in.image_index = _t.fr;
    _in.receiver.status = _t.st;
}

function mt_monsters_on_message(_peer, _t, _d) {
    var _m = mt_mines_state();
    if (_m.mons_floor == undefined || _d[$ "f"] != _m.mons_floor || mt_mines_room() != _m.mons_floor) { return; }
    if (_t == "mv") {
        if (!is_array(_d[$ "l"]) || !is_numeric(_d[$ "s"])) { return; }
        if (is_array(_d[$ "p"])) { mt_monsters_thrown_heard(_peer, _d.s, _d.p); }
        for (var _k = 0; _k < min(200, array_length(_d.l)); _k++) {
            var _r = _d.l[_k];
            if (!is_array(_r) || array_length(_r) < 10) { continue; }
            var _e = mt_monsters_entry(_r[0]) ?? mt_monsters_make_late(_r);
            if (_e == undefined || !mt_monsters_newer(_e, _r[1], _peer.id)) { continue; }
            var _new = _e.ow != _peer.id || _e.ep != _r[1];
            // Sent before what is already known (these messages can overtake each other).
            if (!_new && _d.s < (_e[$ "at"] ?? -1)) { continue; }
            var _spr = string_to_asset(_r[5]);
            if (_spr == undefined && _r[5] != "") { continue; }
            // Dying here by this player's hand, it would never finish in another's.
            if (_e.inst.hit_points <= 0 || (_new && mt_monsters_busy(_e))) { continue; }
            _e.at = _d.s;
            _e.ow = _peer.id;
            _e.ep = _r[1];
            _e.since = __mt_rt().frame;
            _e.to = { x: _r[2], y: _r[3], z: _r[4], spr: _spr, fr: _r[6], d: _r[7], st: _r[8], q: array_length(_r) > 10 ? _r[10] : 0, k: array_length(_r) > 12 ? _r[12] : undefined };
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
        if (_x.inst.hit_points <= 0 || mt_monsters_busy(_x) || !mt_monsters_newer(_x, _d.e, _d.o)) { return; }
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

// This game is at something that cannot be handed over: a mimic somebody opened or
// fed here, a stone that is breaking.
function mt_monsters_busy(_e) {
    if (_e[$ "rest"] == true) { return false; }
    var _in = _e.inst;
    if (_in.object_index == obj_monster_mimic) { return _in.fsm.current_state_id() != MimicState.Idle || _in.fsm.next_state != undefined; }
    return _in.object_index == obj_monster_rock_stack && _in.fsm.current_state_id() == RockStackState.Dying;
}

function mt_monsters_entry(_i) {
    var _e = mt_mines_monster(_i);
    return (_e == undefined || _e.gone || _e[$ "share"] != true || !instance_exists(_e.inst)) ? undefined : _e;
}
