// Mistria Together - MtPlayers.gml: the local player's outgoing pose and the
// other players drawn in our world.
// SPDX-License-Identifier: GPL-3.0-or-later
//
// Movement is the one thing that must feel right, so it gets its own path:
//
//   * A pose is a tiny unreliable message (position, facing, animation) sent
//     20 times a second, only while something changes. A lost one is simply
//     superseded by the next; nothing ever queues up behind a resend.
//   * Each pose carries the sender's frame number. The receiver plays poses
//     back a few frames in the past and interpolates between them on that
//     timeline, so remote players glide at their real speed no matter how
//     unevenly the packets arrive. The playback clock speeds up or slows down
//     slightly to hold the configured delay instead of jumping.
//   * Everything that rarely changes (appearance, held item, tool) travels
//     separately and reliably, only when it changes.

#macro obj_mt_player object("obj_mt_player")
#macro obj_mt_pet object("obj_mt_pet")
#macro MT_POSE_KEEPALIVE 30
#macro MT_TELEPORT_DISTANCE 56
// How far past the newest pose a walking player is drawn on, in frames, while
// the next one is late; and how often a pose is repeated after a stop, so that
// one lost packet does not leave the copy walking on or standing short.
#macro MT_EXTRAPOLATE_FRAMES 6
#macro MT_STOP_RESENDS 2

// ---------------------------------------------------------------------------
// Local player -> network
// ---------------------------------------------------------------------------

// A string naming the place we are in. Players only see each other when their
// keys match.
function mt_location_key() {
    if (GRID == undefined) { return ""; }
    var _key = string(GRID.location_id);
    if (GRID.dyn_index != undefined) { _key += ":" + string(GRID.dyn_index); }
    if (is_dungeon_room(room())) {
        // Shared floors (host setting) are one place per floor number; otherwise
        // each player's floor is their own.
        if (mt_mines_here()) { _key = "dng:" + string(mt_mines_room()); }
        else { _key += ":p" + string(__mt_rt().self_id); }
    }
    return _key;
}

function mt_players_look() {
    return ARI.animation_assets().serialize();
}

// The game's own version and the MOMI mods this game runs, sent in `hi`. A
// guest on another game version leaves (ids, scripts and save fields can
// differ between patches); a different mod list only warns.
function mt_players_game_version() {
    if (is_string(__mt_rt()[$ "dev_gv"])) { return __mt_rt().dev_gv; }
    try { return json_stringify(GAME_VERSION); } catch (_e) { return ""; }
}

function mt_players_mod_list() {
    if (is_struct(__mt_rt()[$ "dev_mods"])) { return __mt_rt().dev_mods; }
    var _out = {};
    try {
        var _mods = global[$ "__mmapi_mods"];
        if (is_struct(_mods)) {
            var _names = struct_get_names(_mods);
            for (var _i = 0; _i < array_length(_names); _i++) {
                if (_names[_i] == MT_MOD) { continue; }
                _out[$ _names[_i]] = string(_mods[$ _names[_i]][$ "version"] ?? "");
            }
        }
    } catch (_e) {}
    return _out;
}

// A peer's `hi` carried its game version and mods.
function mt_players_check_versions(_peer, _d) {
    var _gv = _d[$ "gv"];
    var _mine = mt_players_game_version();
    if (is_string(_gv) && _gv != "" && _mine != "" && _gv != _mine) {
        mt_log("player " + string(_peer.id) + " runs another game version: " + _gv + " vs " + _mine);
        if (_peer.id == __mt_rt().host_id) {
            mt_farm_leave("The host runs another version of Fields of Mistria. Update the game on both sides. Disconnected.");
        }
        return;
    }
    var _theirs = _d[$ "mods"];
    if (!is_struct(_theirs) || (_peer[$ "mods_warned"] ?? false)) { return; }
    var _ours = mt_players_mod_list();
    var _diff = [];
    var _all = array_concat(struct_get_names(_ours), struct_get_names(_theirs));
    for (var _i = 0; _i < array_length(_all); _i++) {
        var _n = _all[_i];
        if (_ours[$ _n] != _theirs[$ _n] && !array_contains(_diff, _n)) { array_push(_diff, _n); }
    }
    if (array_length(_diff) > 0) {
        _peer.mods_warned = true;
        mt_log("mods differ from player " + string(_peer.id) + ": " + string(_diff));
    }
}

function mt_players_send_hello(_to) {
    var _rt = __mt_rt();
    if (!mt_in_world()) {
        // At the overnight summary there is no player object: send on re-entry
        // (the tick resends the hello when the look key is empty).
        _rt.look_sent_key = "";
        return;
    }
    var _look = mt_players_look();
    _rt.look_sent_key = json_stringify(_look);
    mt_send(_to, {
        t: "hi",
        name: string(ARI.name),
        farm: string(ARI.farm_name),
        fid: mt_is_host() ? mt_farm_id() : "",
        hk: mt_farm_host_key(),
        fh: mt_farm_fhid(),
        run: mt_run_id(),
        pid: mt_farm_player_id(),
        pl: mt_money_state().plan != undefined ? 1 : 0,
        ver: MT_VERSION,
        gv: mt_players_game_version(),
        mods: mt_players_mod_list(),
        look: _look,
    });
    // A newcomer also needs our current held item / tool, and a fresh pose.
    _rt.state_sent_key = "";
    _rt.pose_sent = undefined;
}

function mt_players_first_modifier(_par) {
    var _slots = _par.slots;
    var _n = array_length(_slots);
    for (var _i = 0; _i < _n; _i++) {
        var _name = _slots[_i].modifier.animation_name;
        if (_name != undefined) { return _name; }
    }
    return -1;
}

// Slow-changing visual state: attachment (tool in hand), held item, tool glow.
// The tool in a character's hand, -1 for none. Its name since game 1.0.9, a struct
// with the name in it before.
function mt_players_tool_name(_par) {
    var _at = _par.attachment;
    if (_at == undefined) { return -1; }
    return is_struct(_at) ? _at.name : _at;
}

function mt_players_local_state() {
    var _par = obj_ari.par;
    var _state = { t: "ps", att: -1, held: 0, te: _par.tool_effect, rte: _par.render_tool_effect ? 1 : 0 };
    _state.att = mt_players_tool_name(_par);
    var _held = _par.held_sprite;
    if (_held != undefined && _par.held_animal_render_callback == undefined) {
        _state.held = {
            s: asset_to_string(_held.sprite_index),
            i: _held.image_index,
            xo: _held.x_offset,
            fxo: _held.flipped_x_offset,
            yo: _held.y_offset,
            fl: _held.flips ? 1 : 0,
        };
    }
    // A carried animal is drawn by the game's own callback, which only this
    // game has: send the animal's own sprite as the held sprite, drawn the
    // same way (same origin, same offsets) on the other players' copy.
    if (_held != undefined && _par.held_animal_render_callback != undefined) {
        try {
            var _asp = undefined;
            var _aid = ARI.held_animal_id;
            with (obj_player_animal) {
                if (me.idx == _aid) { _asp = { s: asset_to_string(sprite_index), i: image_index }; }
            }
            if (_asp != undefined) {
                _state.held = {
                    s: _asp.s,
                    i: _asp.i,
                    xo: _held.x_offset,
                    fxo: _held.flipped_x_offset,
                    yo: _held.y_offset,
                    fl: _held.flips ? 1 : 0,
                };
            }
        } catch (_ea) { mmapi_warn_rate_limited("mt_held_animal", MT_MOD, "could not send the carried animal: " + string(_ea)); }
    }
    // A mount is drawn by the rider's own game (renderables only it has): send
    // the mount's sprite, and the frame with every pose (`mf`).
    try {
        if (obj_ari.is_mounted() && obj_ari.mount_main.animation != undefined) {
            _state.mn = asset_to_string(obj_ari.mount_main.animation);
            var _top = obj_ari.mount_top.animation;
            if (_top != undefined) { _state.mt = asset_to_string(_top); }
            // Its colour is a palette, as a pet's coat; what it wears lies over it.
            var _ms = ARI.mount.active_sprites();
            if (_ms.lut != undefined) { _state.ml = asset_to_string(_ms.lut); _state.mli = real(_ms.lut_index); }
            if (_ms.base_cosmetic != undefined) { _state.mc = asset_to_string(_ms.base_cosmetic); }
            if (_ms.top_cosmetic != undefined) { _state.mtc = asset_to_string(_ms.top_cosmetic); }
        }
    } catch (_em) { mmapi_warn_rate_limited("mt_mount_send", MT_MOD, "could not send the mount: " + string(_em)); }
    // In a menu or a "new item" window: its monsters stand still (MtMonsters.gml).
    if (game_paused()) { _state.pz = 1; }
    return _state;
}

function mt_players_tick() {
    var _rt = __mt_rt();
    var _cfg = mt_config();
    var _loc = mt_location_key();

    // Keep one ghost instance per peer that shares our location. Room changes
    // destroy instances behind our back, so this is re-checked every frame.
    var _ids = _rt.peer_ids;
    for (var _i = array_length(_ids) - 1; _i >= 0; _i--) {
        var _peer = _rt.peers[$ string(_ids[_i])];
        if (_peer == undefined) { continue; }
        // One peer's ghost failing must not stop the others, nor our own pose below.
        try {
            mt_dev_check_tick("ghost");
            var _has = _peer.inst != undefined && instance_exists(_peer.inst);
            var _want = _peer.loc == _loc && array_length(_peer.buf) > 0;
            if (_want && !_has) {
                mt_players_create_ghost(_peer);
            } else if (!_want && _has) {
                mt_players_destroy_ghost(_peer);
            }
        } catch (_e) { mt_tick_error("ghost", _e); }
    }

    if (_rt.frame % 60 == 0) {
        var _look_key = json_stringify(mt_players_look());
        if (_look_key != _rt.look_sent_key) { mt_players_send_hello(MT_TO_ALL); }
    }

    try { mt_players_step_aside(_loc); } catch (_ea) { mt_tick_error("step_aside", _ea); }

    // Nobody to tell (a newcomer is sent everything when it joins).
    if (array_length(_rt.peer_ids) == 0) { return; }
    if (_rt.frame % _cfg.send_interval != 0) { return; }

    var _state = mt_players_local_state();
    var _state_key = json_stringify(_state);
    if (_state_key != _rt.state_sent_key) {
        _rt.state_sent_key = _state_key;
        _state.s = _rt.frame;   // drawn together with the pose of this moment
        mt_send(MT_TO_ALL, _state);
    }

    var _ari = obj_ari;
    var _par = _ari.par;
    var _anim = _par.base_animation();
    if (_anim == undefined) { _anim = -1; }
    var _pose = {
        t: "p",
        s: _rt.frame,
        l: _loc,
        x: round(_ari.x * 100) / 100,
        y: round(_ari.y * 100) / 100,
        z: round(_ari.z * 100) / 100,
        c: _ari.cardinal,
        a: _anim,
        f: _par.base_current_frame_index(),
        m: mt_players_first_modifier(_par),
        // Falling asleep is a scene too, but whoever lies in bed is seen there.
        q: has_flag(PAUSE_STATUS, PauseStatus.CUTSCENE) && _rt[$ "lying"] == undefined ? 1 : 0,
    };
    try {
        if (_state[$ "mn"] != undefined) {
            // The rider sits higher on the mount: the offset the mount adds.
            _pose.mf = obj_ari.mount_main.animation_frame;
            _pose.mox = obj_ari.par_offset.x - obj_ari.default_par_offset.x;
            _pose.moy = obj_ari.par_offset.y - obj_ari.default_par_offset.y;
        }
    } catch (_ef) {}
    // An animation that waits on its last frame (a cast, a faint), and one that
    // stands still (a tool being charged, a player in a menu): no loop on a copy.
    try {
        if (_par.slots[AnimationSlot.BaseArmLeft].base.end_behavior == PlayerAnimationEndBehavior.HoldLastFrame) { _pose.ah = 1; }
        if (_ari.par_anim_spd == 0 || non_cutscene_pause()) { _pose.az = 1; }
    } catch (_eah) {}
    // Fire Breath: the caster glows while it lasts (the others draw the glow).
    try { if (ARI.fire_breath_time > 0) { _pose.fg = 1; } } catch (_efg) {}
    // A cast bobber: the others see it where it lies (the line is part of the
    // rod's own animation). Its own object must never exist on a copy.
    try {
        if (instance_exists(obj_bobber)) {
            var _bb = instance_find(obj_bobber, 0);
            _pose.bx = round(_bb.x);
            _pose.by = round(_bb.y);
            _pose.bs = asset_to_string(_bb.sprite_index);
            _pose.bi = floor(_bb.image_index);
        } else if (__mt_rt()[$ "dev_bobber"] != undefined) {
            // Developer shortcut (`fake_bobber`): a bobber at a fixed spot, to look at.
            var _fb = __mt_rt().dev_bobber;
            _pose.bx = _fb.x;
            _pose.by = _fb.y;
            _pose.bs = "spr_tool_lure_old_cast";
            _pose.bi = 0;
        }
    } catch (_eb) {}
    // The pet beside its owner: only the owner's game has the object.
    try {
        if (instance_exists(obj_pet)) {
            var _pt = instance_find(obj_pet, 0);
            _pose.px = round(_pt.x);
            _pose.py = round(_pt.y);
            _pose.ps = asset_to_string(_pt.sprite_index);
            _pose.pi = floor(_pt.image_index);
            _pose.pf = _pt.image_xscale < 0 ? -1 : 1;
            // Its coat is a palette the game applies when drawing: send which.
            try {
                if (_pt.sprites.lut != undefined) { _pose.pl = asset_to_string(_pt.sprites.lut); _pose.pli = real(_pt.sprites.lut_index); }
            } catch (_epl) {}
        }
    } catch (_ep) {}
    var _last = _rt.pose_sent;
    var _since = _rt.frame - _rt.pose_sent_frame;
    if (_last != undefined && _since < MT_POSE_KEEPALIVE
        && _last.x == _pose.x && _last.y == _pose.y && _last.z == _pose.z
        && _last.c == _pose.c && _last.a == _pose.a && _last.m == _pose.m && _last.l == _pose.l && _last.q == _pose.q
        && _last[$ "ah"] == _pose[$ "ah"] && _last[$ "az"] == _pose[$ "az"]
        && _last[$ "mf"] == _pose[$ "mf"] && _last[$ "moy"] == _pose[$ "moy"]
        && _last[$ "bx"] == _pose[$ "bx"] && _last[$ "by"] == _pose[$ "by"] && _last[$ "bs"] == _pose[$ "bs"] && _last[$ "bi"] == _pose[$ "bi"] && _last[$ "fg"] == _pose[$ "fg"]
        && _last[$ "px"] == _pose[$ "px"] && _last[$ "py"] == _pose[$ "py"] && _last[$ "ps"] == _pose[$ "ps"] && _last[$ "pi"] == _pose[$ "pi"] && _last[$ "pl"] == _pose[$ "pl"] && _last[$ "pli"] == _pose[$ "pli"]) {
        if ((_rt[$ "pose_resends"] ?? 0) < MT_STOP_RESENDS) {
            _rt.pose_resends += 1;
            mt_players_send_pose(_pose, false);
        }
        return;
    }
    _rt.pose_resends = 0;
    // "h" tells receivers we stood still since the previous pose, so they hold
    // the old position until just before this one instead of sliding slowly.
    if (_last != undefined && _since > _cfg.send_interval * 2) { _pose.h = 1; _pose.hn = _cfg.send_interval; }
    _rt.pose_sent = _pose;
    _rt.pose_sent_frame = _rt.frame;
    mt_players_send_pose(_pose, _last == undefined || _last.l != _pose.l || _last.q != _pose.q);
}

// Everyone comes through a door at the same spot. Whoever arrives where another
// player stands takes a step aside; of two at the same moment, the later player.
function mt_players_step_aside(_loc) {
    var _rt = __mt_rt();
    if (_rt[$ "arrive_loc"] != _loc) {
        _rt.arrive_loc = _loc;
        _rt.arrive = { at: get_timer(), x: obj_ari.x, y: obj_ari.y };
    }
    var _at = _rt[$ "arrive"];
    if (_at == undefined) { return; }
    // In real time: on a slow computer a second is few frames.
    if (get_timer() - _at.at > 750000 || _rt[$ "dev_no_step"] == true || point_distance(_at.x, _at.y, obj_ari.x, obj_ari.y) > 1) { _rt.arrive = undefined; return; }
    if (MIST.is_running() || TAXI.is_traveling() || _rt[$ "lying"] != undefined || obj_ari.is_mounted()) { return; }
    for (var _i = 0; _i < array_length(_rt.peer_ids); _i++) {
        var _peer = mt_peer(_rt.peer_ids[_i]);
        if (_peer == undefined || _peer.loc != _loc || array_length(_peer.buf) == 0 || _peer.moving || _peer.hidden) { continue; }
        // It came after this player, or at the same moment and has the higher number.
        if ((_peer[$ "loc_at"] ?? 0) > _at.at + (_rt.self_id < _peer.id ? -330000 : 660000)) { continue; }
        var _p = _peer.buf[array_length(_peer.buf) - 1];
        if (point_distance(_p.x, _p.y, obj_ari.x, obj_ari.y) > 8) { continue; }
        var _steps = [[14, 0], [-14, 0], [0, 14], [0, -14]];
        for (var _k = 0; _k < 4; _k++) {
            var _x = obj_ari.x + _steps[_k][0];
            var _y = obj_ari.y + _steps[_k][1];
            if (!mt_sync_spot_open(GRID, _x, _y) || mt_players_someone_at(_loc, _x, _y)) { continue; }
            obj_ari.x = _x;
            obj_ari.y = _y;
            break;
        }
        _rt.arrive = undefined;
        return;
    }
}

function mt_players_someone_at(_loc, _x, _y) {
    var _rt = __mt_rt();
    for (var _i = 0; _i < array_length(_rt.peer_ids); _i++) {
        var _peer = mt_peer(_rt.peer_ids[_i]);
        if (_peer == undefined || _peer.loc != _loc || array_length(_peer.buf) == 0) { continue; }
        var _p = _peer.buf[array_length(_peer.buf) - 1];
        if (point_distance(_p.x, _p.y, _x, _y) <= 8) { return true; }
    }
    return false;
}

// Every step goes to the players in the same place, who draw it. The others only
// need to know where this player is: they get one every half second, and at once
// when that changes. With many players about, most of the host's upload is poses.
// At the overnight summary this player is nowhere: the others are told, once.
function mt_players_away() {
    var _rt = __mt_rt();
    var _last = _rt[$ "pose_sent"];
    if (_last == undefined || _rt.frame - _rt.pose_sent_frame < 60 || array_length(_rt.peer_ids) == 0) { return; }
    _rt.pose_sent = undefined;
    mt_send(MT_TO_ALL, { t: "p", s: _rt.frame, l: "", x: _last.x, y: _last.y, z: 0, c: _last.c, a: _last.a, f: 0, m: _last.m, q: 1 });
}

function mt_players_send_pose(_pose, _moved_on) {
    var _rt = __mt_rt();
    var _near = [];
    for (var _i = 0; _i < array_length(_rt.peer_ids); _i++) {
        var _peer = mt_peer(_rt.peer_ids[_i]);
        // Not heard of yet: it may be here.
        if (_peer != undefined && (_peer.last_s < 0 || _peer.loc == _pose.l)) { array_push(_near, _peer.id); }
    }
    if (_moved_on || array_length(_near) == array_length(_rt.peer_ids) || _rt.frame - (_rt[$ "pose_all_frame"] ?? -100000) >= MT_POSE_KEEPALIVE) {
        _rt.pose_all_frame = _rt.frame;
        mt_send(MT_TO_ALL, _pose, true);
        return;
    }
    for (var _n = 0; _n < array_length(_near); _n++) { mt_send(_near[_n], _pose, true); }
}

// ---------------------------------------------------------------------------
// Network -> remote players
// ---------------------------------------------------------------------------

function mt_players_on_hello(_peer, _d) {
    // As long as the companion lets a name be (32): a peer could send any length.
    if (is_string(_d[$ "name"])) { _peer.name = string_copy(_d.name, 1, 32); }
    if (is_string(_d[$ "farm"])) { _peer.farm = string_copy(_d.farm, 1, 64); }
    if (mt_farm_refuses(_peer, _d)) { return; }
    if (_peer.id == __mt_rt().host_id && is_string(_d[$ "fid"]) && _d.fid != "") { mt_farm_check_host(_d.fid, _d[$ "hk"]); }
    mt_net_back_again(_peer, _d[$ "run"]);
    mt_money_on_hello(_peer, _d);
    try { mt_players_check_versions(_peer, _d); } catch (_ev) { mmapi_warn_rate_limited("mt_versions", MT_MOD, "version check failed: " + string(_ev)); }
    if (is_string(_d[$ "fh"])) { _peer.fhkey = string_copy(_d.fh, 1, 40); }
    var _look = _d[$ "look"];
    if (is_struct(_look) && is_array(_look[$ "assets"])) {
        _peer.look = _look;
        _peer.look_key = json_stringify(_look);
        if (_peer.inst != undefined && instance_exists(_peer.inst)) { mt_ghost_apply_look(_peer.inst, _peer); }
    }
}

function mt_players_on_state(_peer, _d) {
    // Poses are drawn a little late, and what the player holds has to change in the
    // same moment, or a tool is gone before its swing ends.
    var _wait = _peer[$ "states"] ?? [];
    var _on = _peer.inst != undefined && instance_exists(_peer.inst);
    if (_on && is_numeric(_d[$ "s"]) && _peer.inst.mt_play >= 0 && array_length(_wait) < 16) {
        array_push(_wait, _d);
        _peer.states = _wait;
        return;
    }
    _peer.states = [];
    mt_players_use_state(_peer, _d);
}

function mt_players_use_state(_peer, _d) {
    _peer.state = _d;
    _peer.state_key = json_stringify(_d);
    if (_peer.inst != undefined && instance_exists(_peer.inst)) { mt_ghost_apply_state(_peer.inst, _peer); }
}

// Those whose moment has come. One from far ahead (the other game started anew, or
// was paused) is not waited for.
function mt_players_due_states(_peer, _play) {
    var _wait = _peer[$ "states"];
    if (_wait == undefined) { return; }
    while (array_length(_wait) > 0 && (_wait[0].s <= _play || _wait[0].s - _play > 90)) {
        var _d = _wait[0];
        array_delete(_wait, 0, 1);
        mt_players_use_state(_peer, _d);
    }
}

function mt_players_sample(_d, _s) {
    return {
        s: _s, x: _d.x, y: _d.y,
        z: is_numeric(_d[$ "z"]) ? _d.z : 0,
        c: _d[$ "c"], a: _d[$ "a"], f: _d[$ "f"], m: _d[$ "m"], mf: _d[$ "mf"], mox: _d[$ "mox"], moy: _d[$ "moy"],
        bx: _d[$ "bx"], by: _d[$ "by"], bs: _d[$ "bs"], bi: _d[$ "bi"],
        px: _d[$ "px"], py: _d[$ "py"], ps: _d[$ "ps"], pi: _d[$ "pi"], pf: _d[$ "pf"], pl: _d[$ "pl"], pli: _d[$ "pli"], fg: _d[$ "fg"],
        ah: _d[$ "ah"], az: _d[$ "az"],
    };
}

// How many frames later than the quickest ones this player's poses come lately. The
// quickest are looked for over the last five to ten seconds: two computers' clocks drift.
function mt_players_note_lateness(_peer, _s, _restart) {
    var _now = __mt_rt().frame;
    var _off = _now - _s;
    if (_restart && _s < _peer.last_s) { _peer.off_until = undefined; _peer.late = 0; }
    if (_peer[$ "off_until"] == undefined) { _peer.off_prev = _off; _peer.off_cur = _off; _peer.off_until = _now + 300; }
    else if (_now >= _peer.off_until) { _peer.off_prev = _peer.off_cur; _peer.off_cur = _off; _peer.off_until = _now + 300; }
    _peer.off_cur = min(_peer.off_cur, _off);
    var _late = _off - min(_peer.off_cur, _peer.off_prev);
    // Up at once, back by about a frame a second.
    _peer.late = max(min(_late, 21), (_peer[$ "late"] ?? 0) - 0.05);
}

function mt_players_gait(_a) {
    return _a == AnimationName.Walk || _a == AnimationName.Run;
}

// Poses go over UDP, which does not keep their order.
function mt_players_late_pose(_peer, _d, _s) {
    var _g = _peer.inst;
    if (_d[$ "l"] != _peer.loc || _g == undefined || !instance_exists(_g) || _s <= _g.mt_play) { return; }
    var _buf = _peer.buf;
    var _i = array_length(_buf) - 1;
    while (_i >= 0 && _buf[_i].s > _s) { _i -= 1; }
    if (_i < 0 || _buf[_i].s == _s) { return; }
    array_insert(_buf, _i + 1, mt_players_sample(_d, _s));
    __mt_rt().poses_late = (__mt_rt()[$ "poses_late"] ?? 0) + 1;
}

function mt_players_on_pose(_peer, _d) {
    var _s = _d[$ "s"];
    if (!is_numeric(_s) || !is_numeric(_d[$ "x"]) || !is_numeric(_d[$ "y"])) { return; }
    if (_s <= _peer.last_s && _peer.last_s - _s < 600) {
        // Overtaken on the way: still good for a gap that is not played yet.
        mt_players_late_pose(_peer, _d, _s);
        return;
    }
    _peer.hidden = _d[$ "q"] == 1;
    var _loc = _d[$ "l"];
    var _buf = _peer.buf;
    var _n = array_length(_buf);
    mt_players_note_lateness(_peer, _s, _loc != _peer.loc || _s < _peer.last_s);
    if (_loc != _peer.loc || _s < _peer.last_s) {
        // Changed room (or the sender restarted): start a fresh timeline.
        if (_loc != _peer.loc) { _peer.loc_at = get_timer(); }
        _peer.loc = _loc;
        _buf = [];
        _peer.buf = _buf;
        _n = 0;
        if (_peer.inst != undefined && instance_exists(_peer.inst)) { _peer.inst.mt_play = -1; }
    }
    if (_n > 0 && _d[$ "h"] == 1) {
        var _prev = _buf[_n - 1];
        // This pose already holds one send interval of walking: hold until then,
        // or those steps are played in a single frame.
        var _hs = _s - (is_numeric(_d[$ "hn"]) ? clamp(_d.hn, 1, 10) : mt_config().send_interval);
        if (_hs > _prev.s) {
            array_push(_buf, { s: _hs, x: _prev.x, y: _prev.y, z: _prev.z, c: _prev.c, a: _prev.a, f: _prev.f, m: _prev.m, mf: _prev[$ "mf"], mox: _prev[$ "mox"], moy: _prev[$ "moy"], bx: _prev[$ "bx"], by: _prev[$ "by"], bs: _prev[$ "bs"], bi: _prev[$ "bi"], px: _prev[$ "px"], py: _prev[$ "py"], ps: _prev[$ "ps"], pi: _prev[$ "pi"], pf: _prev[$ "pf"], pl: _prev[$ "pl"], pli: _prev[$ "pli"], fg: _prev[$ "fg"], ah: _prev[$ "ah"], az: _prev[$ "az"] });
        }
    }
    var _m = array_length(_buf);
    // Going from a walk to a run is still going.
    _peer.moving = _m > 0 && (_d[$ "a"] == _buf[_m - 1].a || mt_players_gait(_d[$ "a"])) && (_d.x != _buf[_m - 1].x || _d.y != _buf[_m - 1].y);
    array_push(_buf, mt_players_sample(_d, _s));
    while (array_length(_buf) > 120) { array_delete(_buf, 0, 1); }
    _peer.last_s = _s;
    _peer.last_pose_frame = __mt_rt().frame;
    mt_map_note(_peer);
}

function mt_players_create_ghost(_peer) {
    var _first = _peer.buf[0];
    var _inst = instance_create_depth(_first.x, _first.y, get_instance_depth(_first.y), obj_mt_player);
    _inst.mt_peer_id = _peer.id;
    _peer.inst = _inst;
    mt_ghost_apply_look(_inst, _peer);
    // A new copy starts with the newest there is.
    var _wait = _peer[$ "states"];
    if (_wait != undefined && array_length(_wait) > 0) {
        _peer.states = [];
        mt_players_use_state(_peer, _wait[array_length(_wait) - 1]);
    }
    mt_ghost_apply_state(_inst, _peer);
    return _inst;
}

function mt_players_destroy_ghost(_peer) {
    if (_peer.inst != undefined && instance_exists(_peer.inst)) { mt_ghost_pet_untouch(_peer.inst); mt_couple_untouch(_peer.inst); }
    if (_peer.inst != undefined && instance_exists(_peer.inst)) { instance_destroy(_peer.inst); }
    _peer.inst = undefined;
}

// ---------------------------------------------------------------------------
// The ghost: another player's character in our room
// ---------------------------------------------------------------------------

function mt_ghost_apply_look(_g, _peer) {
    if (_peer.look == undefined || _g.mt_look_key == _peer.look_key) { return; }
    try {
        var _par = _g.par;
        for (var _i = 0; _i < array_length(_g.mt_assets); _i++) {
            try { _par.remove_asset(_g.mt_assets[_i]); } catch (_e) {}
        }
        var _assets = [];
        var _names = [];
        var _src = _peer.look.assets;
        // A look has about fifteen parts: a longer list is not one, whatever it holds.
        for (var _k = 0; _k < min(array_length(_src), 64); _k++) {
            var _asset = _src[_k];
            // Skip cosmetics this install does not know (e.g. from another mod).
            if (!is_struct(_asset) || PLAYER_ANIMATION_DATABASE.player_assets.get(_asset[$ "name"]) == undefined) { continue; }
            array_push(_assets, { name: _asset.name, lut_index: _asset.lut_index });
            array_push(_names, _asset.name);
        }
        var _paa = player_animation_assets_deserialize({
            assets: _assets,
            skin_tone: _peer.look.skin_tone,
            eyes: _peer.look.eyes,
        });
        _paa.apply_to_par(_par);
        _names = [];
        for (var _m = 0; _m < _paa.assets.count(); _m++) { array_push(_names, _paa.assets.get(_m).name); }
        _g.mt_assets = _names;
        _g.mt_look_key = _peer.look_key;
    } catch (_err) {
        mmapi_warn_rate_limited("mt_look", MT_MOD, "could not apply " + _peer.name + "'s appearance: " + string(_err));
    }
}

function mt_ghost_apply_state(_g, _peer) {
    var _st = _peer.state;
    if (_st == undefined || _g.mt_state_key == _peer.state_key) { return; }
    _g.mt_state_key = _peer.state_key;
    var _par = _g.par;
    try {
        if (_st[$ "att"] == undefined || _st.att == -1) {
            _par.remove_attachment();
        } else {
            _par.set_attachment(_st.att);
        }
    } catch (_e) { _par.remove_attachment(); }
    try {
        var _held = _st[$ "held"];
        if (is_struct(_held)) {
            _par.set_held_sprite(string_to_asset(_held.s), _held.i, _held.xo, _held.yo, _held.fxo, _held.fl == 1);
        } else {
            _par.remove_held_sprite();
        }
    } catch (_e2) { _par.remove_held_sprite(); }
    try {
        _g.mt_mount = is_string(_st[$ "mn"]) ? string_to_asset(_st.mn) : undefined;
        _g.mt_mount_top = is_string(_st[$ "mt"]) ? string_to_asset(_st.mt) : undefined;
        _g.mt_mount_coat = undefined;
        if (_g.mt_mount != undefined && (is_string(_st[$ "ml"]) || is_string(_st[$ "mc"]) || is_string(_st[$ "mtc"]))) {
            _g.mt_mount_coat = { lut: is_string(_st[$ "ml"]) ? string_to_asset(_st.ml) : undefined, li: is_numeric(_st[$ "mli"]) ? _st.mli : 0,
                c: is_string(_st[$ "mc"]) ? string_to_asset(_st.mc) : undefined, tc: is_string(_st[$ "mtc"]) ? string_to_asset(_st.mtc) : undefined };
        }
    } catch (_e3) { _g.mt_mount = undefined; _g.mt_mount_top = undefined; _g.mt_mount_coat = undefined; }
    if (is_numeric(_st[$ "te"])) { _par.tool_effect = _st.te; }
    _par.render_tool_effect = _st[$ "rte"] != 0;
}

// Something to pet where the other player's pet stands. The pet itself is only
// an image here: its owner's game is told (`pp`) and does the petting.
function mt_ghost_pet_touch(_g, _sm) {
    var _t = _g[$ "mt_pet_touch"];
    if (_t == undefined || !instance_exists(_t)) {
        _t = instance_create_depth(_g[$ "mt_pet_x"] ?? _sm.px, _g[$ "mt_pet_y"] ?? _sm.py, 0, obj_mt_pet);
        _g.mt_pet_touch = _t;
    }
    _t.mt_owner = _g.mt_peer_id;
    _t.x = _g[$ "mt_pet_x"] ?? _sm.px;
    _t.y = _g[$ "mt_pet_y"] ?? _sm.py;
    _t.depth = get_instance_depth(_t.y);
    _t.mask_index = string_to_asset(_sm.ps);
}

function mt_ghost_pet_untouch(_g) {
    var _t = _g[$ "mt_pet_touch"];
    if (_t != undefined && instance_exists(_t)) { instance_destroy(_t); }
    _g.mt_pet_touch = undefined;
}

function mt_pet_stroke(_t) {
    obj_ari.enter_action_animation(_t.x, _t.y);
    _t.bark_emitter.emit(BarkId.Heart, BarkType.Thought);
    mt_send(_t.mt_owner, { t: "pp" });
}

// The owner's game: somebody petted the pet. Its heart points count once a day.
function mt_pet_stroked() {
    if (PET == undefined || !PET.unlocked()) { return; }
    if (instance_exists(obj_pet)) {
        var _i = instance_find(obj_pet, 0);
        _i.on_pet();
        _i.bark_emitter.emit(BarkId.Heart, BarkType.Thought);
    } else { PET.pet(); }
}

// The other player's pet as a game renderable, so its coat palette applies as
// on the owner's screen (the player's own object does the same for a mount).
// Without a palette, or if the renderable cannot be made, mt_ghost_draw draws
// the plain sprite.
function mt_ghost_pet_update(_g) {
    try {
        var _sm = _g.mt_sample;
        var _r = _g[$ "mt_pet_r"];
        var _op = mt_peer(_g.mt_peer_id);
        var _on = !(_op != undefined && _op.hidden) && _sm != undefined && is_numeric(_sm[$ "px"]) && is_string(_sm[$ "ps"]) && is_string(_sm[$ "pl"]);
        if (!_on) {
            if (_r != undefined) { _r.animation = undefined; }
            mt_ghost_pet_untouch(_g);
            return;
        }
        mt_ghost_pet_touch(_g, _sm);
        if (_g[$ "mt_pet_bad"] == true) { return; }
        var _fresh = false;
        if (_r == undefined) { _r = _g.create_renderable(); _g.mt_pet_r = _r; _fresh = true; }
        var _lut = string_to_asset(_sm.pl);
        var _uv = sprite_get_uvs(_lut, 0);
        _r.set_lut(_lut, 0);
        _r.set_draw_kind(DrawKind.Animal, _uv[0], _uv[1], real(_sm[$ "pli"] ?? 0));
        _r.alpha = 0.0;
        _r.animation = string_to_asset(_sm.ps);
        _r.animation_frame = is_numeric(_sm[$ "pi"]) ? _sm.pi : 0;
        _r.x = _g[$ "mt_pet_x"] ?? _sm.px;
        _r.y = _g[$ "mt_pet_y"] ?? _sm.py;
        _r.x_scale = (_sm[$ "pf"] ?? 1) < 0 ? -1 : 1;
        _r.depth = get_instance_depth(_r.y);
        _r.depth_sub_offset = 0;
        if (_fresh) { _r.teleport(); }
    } catch (_e) {
        mmapi_warn_rate_limited("mt_pet_r", MT_MOD, "could not draw a pet with its coat: " + string(_e));
        _g.mt_pet_r = undefined;
        _g.mt_pet_bad = true;   // do not make a renderable every frame
    }
}

// The other player's mount as game renderables, for its colour and what it wears: the mount,
// that part's cosmetic, the front part and its cosmetic, at the depths the game gives its own.
// Without either, or if they cannot be made, mt_ghost_draw draws the plain sprites.
function mt_ghost_mount_update(_g, _x, _y) {
    static _sub = [65, 64, -64, -65];
    var _r = _g[$ "mt_mount_r"];
    var _op = mt_peer(_g.mt_peer_id);
    var _coat = _g[$ "mt_mount_coat"];
    if (_g.mt_mount == undefined || _coat == undefined || _g[$ "mt_mount_bad"] == true || (_op != undefined && _op.hidden)) {
        if (_r != undefined) { for (var _k = 0; _k < 4; _k++) { _r[_k].animation = undefined; } }
        return;
    }
    try {
        if (_r == undefined) {
            _r = [];
            for (var _n = 0; _n < 4; _n++) { array_push(_r, _g.create_renderable()); }
            _g.mt_mount_r = _r;
        }
        var _parts = [_g.mt_mount, _coat.c, _g.mt_mount_top, _coat.tc];
        var _mf = _g.mt_sample != undefined && is_numeric(_g.mt_sample[$ "mf"]) ? _g.mt_sample.mf : 0;
        for (var _i = 0; _i < 4; _i++) {
            var _p = _r[_i];
            var _new = _p.animation == undefined;
            _p.animation = _parts[_i];
            if (_parts[_i] == undefined) { continue; }
            if (_i % 2 == 0 && _coat.lut != undefined) {
                var _uv = sprite_get_uvs(_coat.lut, 0);
                _p.set_lut(_coat.lut, 0);
                _p.set_draw_kind(DrawKind.Animal, _uv[0], _uv[1], _coat.li);
                _p.alpha = 0.0;
            } else {
                _p.draw_kind = DrawKind.Normal;
                _p.alpha = 1.0;
            }
            _p.animation_frame = _mf;
            _p.x = _x;
            _p.y = _y + _g.z;
            _p.x_scale = _g.cardinal == Cardinal.West ? -1 : 1;
            _p.depth = _g.depth;
            _p.depth_sub_offset = _sub[_i];
            if (_new) { _p.teleport(); }
        }
    } catch (_e) {
        mmapi_warn_rate_limited("mt_mount_r", MT_MOD, "could not draw a mount in its colour: " + string(_e));
        _g.mt_mount_r = undefined;
        _g.mt_mount_bad = true;
    }
}

function mt_ghost_set_pose(_g, _sample) {
    var _par = _g.par;
    var _c = _sample.c;
    if (is_numeric(_c) && _c != _g.cardinal && _c >= 0 && _c < Cardinal.LEN) {
        _g.cardinal = _c;
        _par.set_cardinal(_c);
    }
    var _a = _sample.a;
    // Any player can send a pose: only animations that exist (N11).
    if (is_numeric(_a) && _a >= 0 && _a < AnimationName.LEN) {
        if (_a != _g.mt_anim) {
            _g.mt_anim = _a;
            _par.set_base_loop();       // whatever the one before did at its end
            _par.set_animation(_a);
            if (is_numeric(_sample.f) && _sample.f > 0) { _par.base_to_frame(_a, _sample.f); }
        } else if (is_numeric(_sample.f) && _sample != _g.mt_sample) {
            // Same animation: nudge the frame only when we drifted visibly.
            var _off = abs(_par.base_current_frame_index() - _sample.f);
            // The last and the first frame of a walk are neighbours, not far apart.
            if (_a == AnimationName.Walk || _a == AnimationName.Run) {
                _off = min(_off, abs(array_length(_par.slots[AnimationSlot.BaseArmLeft].base.animation) - _off));
            }
            if (_off > 1) { _par.base_to_frame(_a, _sample.f); }
        }
    }
    // As it is with the player itself: waiting on the last frame, or standing still.
    if ((_sample[$ "ah"] == 1) != (_g.mt_sample != undefined && _g.mt_sample[$ "ah"] == 1) || _sample[$ "ah"] == 1) {
        if (_sample[$ "ah"] == 1) { _par.set_base_hold_on_last_frame(); } else { _par.set_base_loop(); }
    }
    var _m = _sample.m;
    if (_m != _g.mt_modifier) {
        _g.mt_modifier = _m;
        if (!is_numeric(_m) || _m < 0 || _m >= AnimationName.LEN) {
            _par.unset_all_modifiers();
        } else {
            _par.unset_all_modifiers();
            _par.set_animation(_m);
        }
    }
    _g.mt_sample = _sample;
}

// A ghost that keeps throwing is removed; the tick makes a fresh one for its
// player, so a broken look or pose does not fail every frame for ever (N11).
function mt_ghost_failed(_g) {
    if (max(_g.mt_step_errors, _g.mt_draw_errors) < 60) { return; }
    mt_warn("removing the ghost of player " + string(_g.mt_peer_id) + " after 60 errors in a row");
    var _peer = mt_peer(_g.mt_peer_id);
    if (_peer != undefined) {
        _peer.inst = undefined;
        _peer.look_key = "";    // do not re-apply the same look to the new ghost
        _peer.look = undefined;
    }
    try { instance_destroy(_g); } catch (_e) {}
}

function mt_ghost_step(_g) {
    var _rt = __mt_rt();
    var _peer = mt_peer(_g.mt_peer_id);
    if (_peer == undefined || !_rt.online ) {
        instance_destroy(_g);
        return;
    }
    var _buf = _peer.buf;
    var _n = array_length(_buf);
    if (_n == 0) { return; }

    // On an uneven line, as far behind as its poses are late.
    var _delay = clamp((_peer[$ "late"] ?? 0) + 3, mt_config().draw_delay, 24);
    var _moving = _peer.moving;
    var _newest = _buf[_n - 1].s;
    var _latest = _newest;
    // A player standing still sends a pose only every MT_POSE_KEEPALIVE frames.
    // Their time runs on all the same: otherwise the playback is ahead or
    // behind by a random amount when they walk again, and stutters.
    if (!_moving) { _latest += min(_rt.frame - _peer.last_pose_frame, MT_POSE_KEEPALIVE); }
    if (_g.mt_play < 0 || _latest - _g.mt_play > 90 || _g.mt_play - _latest > 30) {
        _g.mt_play = _latest - _delay;
    } else {
        // Hold `_delay` frames behind the newest pose by gently bending time.
        var _lag = _latest - _g.mt_play;
        _g.mt_play += 1 + clamp((_lag - _delay) * 0.04, -0.3, 0.6);
    }
    if (_moving) { _g.mt_play = min(_g.mt_play, _newest + MT_EXTRAPOLATE_FRAMES); }
    var _play = _g.mt_play;

    while (_n >= 2 && _buf[1].s <= _play) {
        if (_n == 2 && _moving) { break; }  // keep two to walk on from
        array_delete(_buf, 0, 1);
        _n -= 1;
    }
    var _a = _buf[0];
    var _nx = _a.x;
    var _ny = _a.y;
    var _nz = _a.z;
    var _pose = _a;
    var _px = _a[$ "px"];
    var _py = _a[$ "py"];
    if (_n >= 2 && _play > _a.s) {
        var _b = _buf[1];
        var _t = min((_play - _a.s) / (_b.s - _a.s), _moving ? 1 + MT_EXTRAPOLATE_FRAMES / (_b.s - _a.s) : 1);
        // A rider covers that distance by itself when some poses are lost.
        var _warp = max(MT_TELEPORT_DISTANCE, 4 * (_b.s - _a.s));
        if (abs(_b.x - _a.x) > _warp || abs(_b.y - _a.y) > _warp) {
            _t = 1;     // a warp, not a walk: do not slide across the map
        }
        _nx = lerp(_a.x, _b.x, _t);
        _ny = lerp(_a.y, _b.y, _t);
        _nz = lerp(_a.z, _b.z, _t);
        if (_t >= 0.5) { _pose = _b; }
        if (is_numeric(_px) && is_numeric(_py) && is_numeric(_b[$ "px"]) && is_numeric(_b[$ "py"])
            && abs(_b.px - _px) <= _warp && abs(_b.py - _py) <= _warp) {
            _px = lerp(_px, _b.px, min(_t, 1));
            _py = lerp(_py, _b.py, min(_t, 1));
        } else if (_t >= 0.5) {
            _px = _b[$ "px"];
            _py = _b[$ "py"];
        }
    }
    // With the pose that is drawn; without a new one (the player stands) by the time.
    mt_players_due_states(_peer, _n >= 2 ? _pose.s : _play);
    _g.mt_pet_x = _px;
    _g.mt_pet_y = _py;
    _g.x = _nx;
    _g.y = _ny;
    _g.z = _nz;
    _g.depth = get_instance_depth(_ny);
    // On the same line the player's own character is in front.
    if (instance_exists(obj_ari) && _g.depth == obj_ari.depth) { _g.depth += 1; }
    if (_pose != _g.mt_sample) { mt_ghost_set_pose(_g, _pose); }
    mt_ghost_pet_update(_g);
    // Fire Breath on the other player: the body glow the caster's own game
    // draws (`emit_fire`, `obj_ari.gml`). The puffs themselves are not copied.
    try {
        if (_g.mt_sample != undefined && _g.mt_sample[$ "fg"] == 1) {
            var _pd = fiddle_get("player");
            _g.par.blend = {
                src_mode: bm_src_alpha,
                dest_mode: bm_one,
                color: make_color_rgb(_pd.fire_effect_body[0], _pd.fire_effect_body[1], _pd.fire_effect_body[2]),
                alpha: _pd.fire_effect_body_alpha_anchor + sin(__mt_rt().frame * 2 * pi / _pd.fire_effect_body_time) * _pd.fire_effect_body_alpha_range,
            };
        } else {
            _g.par.blend = undefined;
        }
    } catch (_efb) { _g.par.blend = undefined; mmapi_warn_rate_limited("mt_glow", MT_MOD, "could not glow a ghost: " + string(_efb)); }
    // The flame puffs: pictures only (the real `obj_fire_breath` has damage and
    // is never made on a copy): a puff leaves the caster every few frames in the
    // direction it faces, drifts, and goes out.
    try {
        var _pf = _g[$ "mt_puffs"];
        if (_pf == undefined) { _pf = []; _g.mt_puffs = _pf; }
        if (_g.mt_sample != undefined && _g.mt_sample[$ "fg"] == 1 && _g.mt_sample[$ "c"] != undefined && (__mt_rt().frame mod 4) == 0) {
            var _pd2 = fiddle_get("player");
            var _ang = cardinal_to_angle(_g.mt_sample.c);
            array_push(_pf, {
                x: _nx + lengthdir_x(_pd2.fire_effect_offset, _ang),
                y: _ny + lengthdir_y(_pd2.fire_effect_offset, _ang) - 12,
                dx: lengthdir_x(_pd2.fire_effect_speed, _ang),
                dy: lengthdir_y(_pd2.fire_effect_speed, _ang),
                age: 0,
            });
        }
        for (var _pi = array_length(_pf) - 1; _pi >= 0; _pi--) {
            var _p1 = _pf[_pi];
            _p1.x += _p1.dx;
            _p1.y += _p1.dy;
            _p1.age += 1;
            if (_p1.age > 30) { array_delete(_pf, _pi, 1); }
        }
    } catch (_epf) { _g.mt_puffs = []; mmapi_warn_rate_limited("mt_puffs", MT_MOD, "could not move fire puffs: " + string(_epf)); }
    _g.par.animate(_g.mt_sample != undefined && _g.mt_sample[$ "az"] == 1 ? 0 : _g.par_anim_spd);

    mt_ghost_mount_update(_g, _nx, _ny);

    if (_g.shadow_caster != undefined) {
        _g.shadow_caster.x = _nx;
        _g.shadow_caster.y = _ny;
        // None under a swimmer, as in the game, nor for a player in a scene.
        _g.shadow_caster.animation = (_peer.hidden || _g.mt_anim == AnimationName.Swim || _g.mt_anim == AnimationName.SwimIdle) ? undefined : spr_npc_shadow;
    }
}

function mt_ghost_draw(_g, _draw_x, _draw_y) {
    var _hp = mt_peer(_g.mt_peer_id);
    if (_hp != undefined && _hp.hidden) { return; }     // in a scene
    mt_dev_check_ghost_draw();
    var _x = _draw_x ?? _g.x;
    var _y = _draw_y ?? _g.y;
    var _mf = (_g.mt_sample != undefined && is_numeric(_g.mt_sample[$ "mf"])) ? _g.mt_sample.mf : 0;
    var _mxs = _g.cardinal == Cardinal.West ? -1 : 1;
    // The game orders a rider and its mount with the draw's depth sub-offset
    // (mount_per_frame: the mount 65, its front part -64, the rider 0 and up).
    var _plain = _g[$ "mt_mount_coat"] == undefined || _g[$ "mt_mount_bad"] == true;
    if (_g.mt_mount != undefined && _plain) {
        gpu_set_depth_sub_offset(65);
        draw_sprite_ext(_g.mt_mount, _mf, _x, _y + _g.z, _mxs, 1, 0, c_white, 1);
    }
    var _rox = 0;
    var _roy = 0;
    if (_g.mt_mount != undefined && _g.mt_sample != undefined) {
        if (is_numeric(_g.mt_sample[$ "mox"])) { _rox = _g.mt_sample.mox; }
        if (is_numeric(_g.mt_sample[$ "moy"])) { _roy = _g.mt_sample.moy; }
    }
    _g.par.draw(_x + _g.par_offset.x + _rox, _y + _g.par_offset.y + _roy + _g.z, _g.depth);
    if (_g.mt_mount_top != undefined && _plain) {
        gpu_set_depth_sub_offset(-64);
        draw_sprite_ext(_g.mt_mount_top, _mf, _x, _y + _g.z, _mxs, 1, 0, c_white, 1);
    }
    if (_g.mt_mount != undefined) { gpu_set_depth_sub_offset(0); }
    // Fire Breath puffs of the other player (pictures only, see the tick).
    try {
        var _pfl = _g[$ "mt_puffs"];
        if (_pfl != undefined) {
            for (var _pj = 0; _pj < array_length(_pfl); _pj++) {
                var _q = _pfl[_pj];
                draw_sprite_ext(spr_fx_dragons_breath, min(5, floor(_q.age / 5)), _q.x, _q.y, 1, 1, 0, c_white, 1 - _q.age / 40);
            }
        }
    } catch (_epd2) {}
    // The other player's pet, if it has one out (the pet is the owner's: this
    // game has no object for it).
    var _smq = _g.mt_sample;
    if (_smq != undefined && (_g[$ "mt_pet_r"] == undefined || !is_string(_smq[$ "pl"])) && is_numeric(_smq[$ "px"]) && is_string(_smq[$ "ps"])) {
        try {
            draw_sprite_ext(string_to_asset(_smq.ps), is_numeric(_smq[$ "pi"]) ? _smq.pi : 0, _g[$ "mt_pet_x"] ?? _smq.px, _g[$ "mt_pet_y"] ?? _smq.py, _smq[$ "pf"] ?? 1, 1, 0, c_white, 1);
        } catch (_epd) { mmapi_warn_rate_limited("mt_pet_draw", MT_MOD, "could not draw a pet: " + string(_epd)); }
    }
    // The bobber the other player cast, if any.
    var _smp = _g.mt_sample;
    if (_smp != undefined && is_numeric(_smp[$ "bx"]) && is_string(_smp[$ "bs"])) {
        try {
            var _bsp = string_to_asset(_smp.bs);
            // The line: a thin thread from about the rod tip to the bobber (a
            // pixel stretched along it; in its own guard so a failure here can
            // never take the bobber with it).
            try {
                var _lx = _g.x;
                var _ly = _g.y + _g.z - 18;
                draw_sprite_ext(spr_pixel, 0, _lx, _ly, point_distance(_lx, _ly, _smp.bx, _smp.by - 2), 1,
                    point_direction(_lx, _ly, _smp.bx, _smp.by - 2), make_color_rgb(235, 235, 235), 0.8);
            } catch (_eth) { mmapi_warn_rate_limited("mt_thread_draw", MT_MOD, "could not draw a fishing thread: " + string(_eth)); }
            draw_sprite_ext(_bsp, is_numeric(_smp[$ "bi"]) ? _smp.bi : 0, _smp.bx, _smp.by, 1, 1, 0, c_white, 1);
        } catch (_ebd) { mmapi_warn_rate_limited("mt_bobber_draw", MT_MOD, "could not draw a bobber: " + string(_ebd)); }
    }
    if (mt_config().name_tags) {
        var _peer = mt_peer(_g.mt_peer_id);
        if (_peer != undefined) { mt_ui_draw_name_tag(_peer.name, _x, _y + _g.z + _roy - 44); }
    }
}

object_create(
    "obj_mt_pet",
    object_reserve("par_interactable"),
    {
        sprite_index: undefined,
        create: function() {
            event_inherit(ObjectEvent.Create);
            self.mt_owner = -1;
            self.bark_emitter = new BarkEmitter(self, 0, -20);
            self.register_interaction(InputId.SecondaryInteract, "misc_local/pet", function() { mt_pet_stroke(self); }, function() {
                return ARI.held_animal_id == undefined && SCREEN_FADER.is_in() && obj_ari.fsm.current_state_id() != PlayerState.Swim && !obj_ari.is_mounted();
            });
        },
        draw: function(draw_x, draw_y, alpha) {},
    }
);

object_create(
    "obj_mt_player",
    undefined,
    {
        sprite_index: undefined,
        create: function() {
            self.z = 0;
            self.depth = get_instance_depth(self.y);
            self.par = new PlayerAnimationRuntime();
            self.par.cardinal = Cardinal.South;
            self.cardinal = Cardinal.South;
            self.par.set_animation(AnimationName.Idle);

            var _player_data = fiddle_get("player");
            self.par_offset = fiddle_deserialize_vec2(_player_data.par.offset);
            self.par_anim_spd = _player_data.par.anim_speed;

            self.mt_peer_id = -1;
            self.mt_play = -1;
            self.mt_sample = undefined;
            self.mt_anim = AnimationName.Idle;
            self.mt_modifier = -1;
            self.mt_look_key = "";
            self.mt_state_key = "";
            self.mt_assets = [];
            self.mt_mount = undefined;
            self.mt_mount_top = undefined;
            self.mt_puffs = [];
            // Failures in a row, counted apart: a step that works must not
            // forgive a draw that does not (N11, R5).
            self.mt_step_errors = 0;
            self.mt_draw_errors = 0;

            self.shadow_caster = undefined;
            try {
                self.shadow_caster = SHADOW_GRID.caster_create(self);
                self.shadow_caster.animation = spr_npc_shadow;
            } catch (_e) {
                self.shadow_caster = undefined;
            }
        },
        step: function() {
            try {
                mt_ghost_step(self);
                self.mt_step_errors = 0;
            } catch (_e) {
                mmapi_warn_rate_limited("mt_ghost_step", MT_MOD, "ghost step failed: " + string(_e));
                self.mt_step_errors += 1;
                mt_ghost_failed(self);
            }
        },
        draw: function(draw_x, draw_y, alpha) {
            try {
                mt_ghost_draw(self, draw_x, draw_y);
                self.mt_draw_errors = 0;
            } catch (_e) {
                mmapi_warn_rate_limited("mt_ghost_draw", MT_MOD, "ghost draw failed: " + string(_e));
                self.mt_draw_errors += 1;
                mt_ghost_failed(self);
            }
        },
    }
);
