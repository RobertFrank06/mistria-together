// Mistria Together - MtRanch.gml: animals bought and sold, and the house's
// wallpaper and flooring, by any player (DESIGN.md section 3).
// SPDX-License-Identifier: GPL-3.0-or-later
//
// Nothing here hooks the game's menus: each game compares what it has once a
// second and tells what is new. A guest tells the host, the host decides and
// passes it on. Messages: aa (new animal), ar (animal gone), ax (the host has no
// room for it), de (a room's wallpaper or flooring).

// --- animals ------------------------------------------------------------------------

// Called by the daycare scan with where every animal was (`_was`) and is (`_now`).
function mt_ranch_scan(_was, _now) {
    var _to = mt_is_host() ? MT_TO_ALL : MT_TO_HOST;
    var _names = struct_get_names(_now);
    for (var _i = 0; _i < array_length(_names); _i++) {
        if (_was[$ _names[_i]] != undefined) { continue; }
        var _a = find_animal(real(_names[_i]), true);
        if (_a != undefined) { mt_send(_to, { t: "aa", w: _now[$ _names[_i]], a: _a.serialize() }); }
    }
    var _old = struct_get_names(_was);
    for (var _k = 0; _k < array_length(_old); _k++) {
        if (_now[$ _old[_k]] == undefined) { mt_send(_to, { t: "ar", i: real(_old[_k]) }); }
    }
}

function mt_ranch_stable(_dyn) {
    var _list = get_buildings();
    for (var _b = 0; _b < _list.count(); _b++) {
        var _bb = _list.get(_b);
        if (_bb.dyn_index == _dyn && _bb[$ "stable"] != undefined) { return _bb.stable; }
    }
    return undefined;
}

// Put an animal another game told about into its building. False without room.
function mt_ranch_add(_w, _data) {
    if (find_animal(_data.idx, true) != undefined) { return true; }
    var _stable = _w == -1 ? undefined : mt_ranch_stable(_w);
    if (_w != -1 && (_stable == undefined || _stable.availability() <= 0)) { return false; }
    var _a = new PlayerAnimal(string_to_animal_kind(_data.kind), _data.variant, string_to_sex(_data.sex));
    _a.deserialize(_data);
    if (_w == -1) { DAYCARE.push(_a); } else { _stable.register(_a); }
    var _p = mt_progress_state();
    if (_p[$ "places"] != undefined) { _p.places[$ string(_a.idx)] = _w; }
    return true;
}

function mt_ranch_remove(_idx) {
    var _a = find_animal(_idx, true);
    if (_a == undefined || _a[$ "is_pet"] == true) { return undefined; }
    // The seller's own game drops a breeding treat; this one must not drop another.
    _a.ate_breeding_treat = false;
    if (_a[$ "instance"] != undefined && instance_exists(_a.instance)) { instance_destroy(_a.instance); }
    if (_a.idx == ARI.held_animal_id) { ARI.held_animal_id = undefined; }
    if (_a.idx == ARI.mount_mirroring_animal) { ARI.mount_mirroring_animal = undefined; }
    var _dc = DAYCARE.find_lazy(_a);
    if (_dc != undefined) { DAYCARE.remove(_dc); } else { _a.stable.deregister(_a); }
    var _p = mt_progress_state();
    if (_p[$ "places"] != undefined) { struct_remove(_p.places, string(_idx)); }
    return _a;
}

function mt_ranch_pass_on(_from, _msg) {
    var _rt = __mt_rt();
    for (var _i = 0; _i < array_length(_rt.peer_ids); _i++) {
        if (_rt.peer_ids[_i] != _from) { mt_send(_rt.peer_ids[_i], _msg); }
    }
}

// What a variant costs at Hayden's (AdoptionMenu.gml).
function mt_ranch_price(_a) {
    var _pt = ANIMAL_PROTOTYPES[_a.kind];
    return floor(_pt.pricing.buy_price * _pt.pricing.tier_sell_price_multipliers[_pt.variants.get(_a.variant).tier]);
}

// --- wallpaper and flooring ---------------------------------------------------------

function mt_ranch_decor_now() {
    var _out = {};
    var _w = DECOR.serialize_wallpapers();
    var _f = DECOR.serialize_floorings();
    var _rooms = struct_get_names(_w);
    for (var _i = 0; _i < array_length(_rooms); _i++) {
        _out[$ _rooms[_i]] = { w: _w[$ _rooms[_i]], f: _f[$ _rooms[_i]] };
    }
    return _out;
}

function mt_ranch_decor_scan() {
    var _s = mt_sync_state();
    if (!mt_is_host() && !_s.adopted) { return; }
    var _p = mt_progress_state();
    var _now = mt_ranch_decor_now();
    if (_p[$ "decor"] == undefined || _p[$ "decor_applied"] != _s.applied) {
        _p.decor = _now;
        _p.decor_applied = _s.applied;
        return;
    }
    var _rooms = struct_get_names(_now);
    for (var _i = 0; _i < array_length(_rooms); _i++) {
        var _r = _rooms[_i];
        if (_p.decor[$ _r] != undefined && json_stringify(_p.decor[$ _r]) == json_stringify(_now[$ _r])) { continue; }
        mt_send(mt_is_host() ? MT_TO_ALL : MT_TO_HOST, { t: "de", r: _r, w: _now[$ _r].w, f: _now[$ _r].f });
    }
    _p.decor = _now;
}

function mt_ranch_decor_apply(_d) {
    if (!is_string(_d[$ "r"]) || !is_struct(_d[$ "w"]) || !is_struct(_d[$ "f"]) || DECOR.wallpapers[$ _d.r] == undefined) { return false; }
    // The game's own readers check the names.
    var _wl = {};
    _wl[$ _d.r] = _d.w;
    var _wall = deserialize_wallpapers(_wl)[$ _d.r];
    var _fl = {};
    _fl[$ _d.r] = _d.f;
    var _floor = deserialize_floorings(_fl)[$ _d.r];
    if (try_string_to_asset("tile_furniture_" + string(_wall.wallpaper)) == undefined) { return false; }
    if (try_string_to_asset("tile_furniture_" + string(_floor.flooring)) == undefined) { return false; }
    DECOR.wallpapers[$ _d.r] = _wall;
    DECOR.floorings[$ _d.r] = _floor;
    if (CURRENT_LOCATION_ID != undefined && location_id_to_string(CURRENT_LOCATION_ID) == _d.r) {
        DECOR.apply_wallpaper(_wall.wallpaper, _wall.door_mold_sprite, false, _wall.infusion);
        DECOR.apply_flooring(_floor.flooring, false, _floor.infusion);
    }
    var _p = mt_progress_state();
    if (_p[$ "decor"] != undefined) { _p.decor[$ _d.r] = mt_ranch_decor_now()[$ _d.r]; }
    return true;
}

// Host: a world was sent before these changes: tell the player who loaded it.
function mt_ranch_catch_up(_to, _animals, _decor) {
    var _now = mt_progress_animal_places();
    var _was = {};
    var _names = struct_get_names(_animals);
    for (var _i = 0; _i < array_length(_names); _i++) {
        _was[$ _names[_i]] = true;
        if (_now[$ _names[_i]] == undefined) { mt_send(_to, { t: "ar", i: real(_names[_i]) }); }
    }
    var _here = struct_get_names(_now);
    for (var _k = 0; _k < array_length(_here); _k++) {
        if (_was[$ _here[_k]] != undefined) { continue; }
        var _a = find_animal(real(_here[_k]), true);
        if (_a != undefined) { mt_send(_to, { t: "aa", w: _now[$ _here[_k]], a: _a.serialize() }); }
    }
    if (!is_struct(_decor)) { return; }
    var _dn = mt_ranch_decor_now();
    var _rooms = struct_get_names(_dn);
    for (var _r = 0; _r < array_length(_rooms); _r++) {
        if (json_stringify(_dn[$ _rooms[_r]]) == json_stringify(_decor[$ _rooms[_r]])) { continue; }
        mt_send(_to, { t: "de", r: _rooms[_r], w: _dn[$ _rooms[_r]].w, f: _dn[$ _rooms[_r]].f });
    }
}

function mt_ranch_on_message(_peer, _t, _d) {
    try {
        var _host = mt_is_host();
        if (!_host && _peer.id != __mt_rt().host_id) { return; }
        switch (_t) {
            case "aa":
                if (!is_struct(_d[$ "a"]) || !is_numeric(_d.a[$ "idx"]) || !is_numeric(_d[$ "w"])) { return; }
                var _in = mt_ranch_add(_d.w, _d.a);
                if (!_host) { break; }
                if (_in) { mt_ranch_pass_on(_peer.id, _d); }
                else {
                    // What stands there now may not have fitted at the guest's: again.
                    mt_send(_peer.id, { t: "ax", i: _d.a.idx });
                    var _full = mt_ranch_stable(_d.w);
                    if (_full != undefined) {
                        var _in_it = _full.animals();
                        for (var _k = 0; _k < _in_it.count(); _k++) {
                            mt_send(_peer.id, { t: "aa", w: _d.w, a: _in_it.get(_k).serialize() });
                        }
                    }
                }
                break;
            case "ar":
                if (!is_numeric(_d[$ "i"])) { return; }
                mt_ranch_remove(_d.i);
                if (_host) { mt_ranch_pass_on(_peer.id, _d); }
                break;
            case "ax":
                // Somebody else took the last place: the animal goes back to the shop.
                var _back = _host ? undefined : mt_ranch_remove(_d[$ "i"]);
                if (_back != undefined) {
                    ARI.modify_gold(mt_ranch_price(_back));
                    mt_ui_toast("There was no room left for " + string(_back.name) + ": you got the gold back");
                }
                break;
            case "de":
                if (mt_ranch_decor_apply(_d) && _host) { mt_ranch_pass_on(_peer.id, _d); }
                break;
        }
    } catch (_e) {
        mmapi_warn_rate_limited("mt_ranch_msg", MT_MOD, "could not apply " + string(_t) + ": " + string(_e));
    }
}
