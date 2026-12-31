// Mistria Together - MtRanch.gml: animals bought and sold, and the house's
// wallpaper and flooring, by any player (DESIGN.md section 3).
// SPDX-License-Identifier: GPL-3.0-or-later
//
// Nothing here hooks the game's menus: each game compares what it has once a
// second and tells what is new. A guest tells the host, the host decides and
// passes it on. Messages: aa (new animal), ar (animal gone), ax (the host has no
// room for it), tf (feed in a trough), de (a room's wallpaper or flooring), am (where the animals walk).

// --- animals ------------------------------------------------------------------------

// Called by the daycare scan with where every animal was (`_was`) and is (`_now`).
function mt_ranch_scan(_was, _now) {
    var _to = mt_is_host() ? MT_TO_ALL : MT_TO_HOST;
    var _names = struct_get_names(_now);
    for (var _i = 0; _i < array_length(_names); _i++) {
        if (_was[$ _names[_i]] != undefined) { continue; }
        var _a = find_animal(real(_names[_i]), true);
        mt_ranch_unsold(_names[_i]);
        if (_a != undefined) { mt_send(_to, { t: "aa", w: _now[$ _names[_i]], a: _a.serialize() }); }
    }
    var _old = struct_get_names(_was);
    for (var _k = 0; _k < array_length(_old); _k++) {
        if (_now[$ _old[_k]] != undefined) { continue; }
        mt_send(_to, { t: "ar", i: real(_old[_k]) });
        mt_ranch_sold(real(_old[_k]), -1);
    }
    // What this player would get for each, for one that was sold already (`ax`).
    var _p = mt_progress_state();
    if (mt_is_host()) { return; }
    if (_p[$ "worth"] == undefined) { _p.worth = {}; }
    for (var _w = 0; _w < array_length(_names); _w++) {
        var _wa = find_animal(real(_names[_w]), true);
        if (_wa != undefined) { _p.worth[$ _names[_w]] = _wa.sell_value(); }
    }
}

// A new animal can get the number of one that was sold.
function mt_ranch_unsold(_idx) {
    var _sold = mt_progress_state()[$ "sold"];
    if (_sold != undefined) { struct_remove(_sold, string(_idx)); }
}

// Host: who sold an animal first. True if that was somebody else than `_who`.
function mt_ranch_sold(_idx, _who) {
    var _p = mt_progress_state();
    if (_p[$ "sold"] == undefined) { _p.sold = {}; }
    var _first = _p.sold[$ string(_idx)];
    if (_first == undefined) { _p.sold[$ string(_idx)] = _who; return false; }
    return _first != _who;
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
    mt_ranch_unsold(_a.idx);
    if (_w == -1) { DAYCARE.push(_a); } else { _stable.register(_a); }
    var _p = mt_progress_state();
    if (_p[$ "places"] != undefined) { _p.places[$ string(_a.idx)] = _w; }
    return true;
}

function mt_ranch_remove(_idx) {
    var _a = find_animal(_idx, true);
    if (_a == undefined || _a[$ "is_pet"] == true) { return undefined; }
    mt_ranch_close_menus();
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

// An animal went or moved: a menu that still lists it would sell or move it again, and
// the game stops on one that is in no building.
function mt_ranch_close_menus() {
    if (ANCHOR.get_menu(Menu.SellAnimals) == undefined && ANCHOR.get_menu(Menu.Daycare) == undefined && ANCHOR.get_menu(Menu.Animal) == undefined) { return; }
    for (var _i = ANCHOR.open_menus.count() - 1; _i >= 0; _i--) {
        var _menu = ANCHOR.open_menus.get(_i);
        if (_menu.type == Menu.Popup || _menu.data.pause != PauseStatus.EMPTY) { _menu.close(); }
    }
}

// --- troughs --------------------------------------------------------------------------
// The host's troughs count: its night feeds from them. A guest tells what it put in, the
// host puts it into its own and tells everybody what lies there now.

function mt_ranch_trough_sides(_stable) {
    return _stable.building.prototype.double_manger ? [_stable.left_inventory, _stable.right_inventory] : [_stable.inventory];
}

// The names of what lies in one, all sides after each other; "" is a free place.
function mt_ranch_trough_list(_stable) {
    var _out = [];
    var _sides = mt_ranch_trough_sides(_stable);
    for (var _i = 0; _i < array_length(_sides); _i++) {
        for (var _k = 0; _k < array_length(_sides[_i]); _k++) {
            array_push(_out, _sides[_i][_k] == undefined ? "" : item_id_to_string(_sides[_i][_k].item_id));
        }
    }
    return _out;
}

function mt_ranch_troughs_now() {
    var _out = {};
    var _list = get_buildings();
    for (var _b = 0; _b < _list.count(); _b++) {
        var _bb = _list.get(_b);
        if (_bb[$ "stable"] != undefined) { _out[$ string(_bb.dyn_index)] = mt_ranch_trough_list(_bb.stable); }
    }
    return _out;
}

function mt_ranch_trough_set(_stable, _at, _name) {
    var _sides = mt_ranch_trough_sides(_stable);
    for (var _i = 0; _i < array_length(_sides); _i++) {
        var _n = array_length(_sides[_i]);
        if (_at >= _n) { _at -= _n; continue; }
        var _side = _sides[_i];
        var _had = _side[_at] == undefined ? "" : item_id_to_string(_side[_at].item_id);
        if (_had == _name) { return; }
        _side[@ _at] = _name == "" ? undefined : new LiveItem(string_to_item_id(_name));
        return;
    }
}

// Whether this is feed for the animals of that building.
function mt_ranch_is_feed(_stable, _name) {
    var _id = is_string(_name) ? try_string_to_item_id(_name) : undefined;
    if (_id == undefined) { return false; }
    var _feed = ITEM_PROTOTYPES[_id][$ "animal_feed"];
    return _feed != undefined && _feed.animal_size == _stable.building.prototype.permitted_animal_size;
}

// Four times a second: what changed in them.
function mt_ranch_trough_scan() {
    var _s = mt_sync_state();
    if (!mt_is_host() && !_s.adopted) { return; }
    var _p = mt_progress_state();
    var _now = mt_ranch_troughs_now();
    // A new day or a new world: as it is, nobody put that in.
    var _key = string(CALENDAR.time) + ":" + string(_s.applied);
    if (_p[$ "troughs"] == undefined || _p.trough_key != _key) {
        _p.troughs = _now;
        _p.trough_key = _key;
        return;
    }
    var _dyns = struct_get_names(_now);
    for (var _i = 0; _i < array_length(_dyns); _i++) {
        var _l = _now[$ _dyns[_i]];
        var _was = _p.troughs[$ _dyns[_i]];
        if (_was == undefined || array_length(_was) != array_length(_l) || json_stringify(_l) == json_stringify(_was)) { continue; }
        if (mt_is_host()) { mt_send(MT_TO_ALL, { t: "tf", c: CALENDAR.time, w: real(_dyns[_i]), l: _l }); continue; }
        var _put = [];
        for (var _k = 0; _k < array_length(_l); _k++) {
            if (_l[_k] != "" && _l[_k] != _was[_k]) { array_push(_put, [_k, _l[_k]]); }
        }
        if (array_length(_put) > 0) { mt_send(MT_TO_HOST, { t: "tf", w: real(_dyns[_i]), a: _put }); }
    }
    _p.troughs = _now;
}

function mt_ranch_trough_heard(_peer, _d) {
    if (!is_numeric(_d[$ "w"])) { return; }
    var _stable = mt_ranch_stable(_d.w);
    var _p = mt_progress_state();
    if (mt_is_host()) {
        if (!is_array(_d[$ "a"])) { return; }
        var _back = [];
        for (var _i = 0; _i < min(64, array_length(_d.a)); _i++) {
            var _one = _d.a[_i];
            if (!is_array(_one) || array_length(_one) != 2 || !is_numeric(_one[0])) { continue; }
            if (_stable == undefined) { array_push(_back, _one[1]); continue; }
            if (!mt_ranch_is_feed(_stable, _one[1])) { continue; }
            var _l = mt_ranch_trough_list(_stable);
            var _at = _one[0] >= 0 && _one[0] < array_length(_l) && _l[_one[0]] == "" ? _one[0] : (array_index(_l, "") ?? -1);
            if (_at < 0) { array_push(_back, _one[1]); } else { mt_ranch_trough_set(_stable, _at, _one[1]); }
        }
        if (array_length(_back) > 0) { mt_send(_peer.id, { t: "tf", w: _d.w, b: _back }); }
        if (_stable == undefined) { return; }
        var _new = mt_ranch_trough_list(_stable);
        if (_p[$ "troughs"] != undefined) { _p.troughs[$ string(_d.w)] = _new; }
        mt_send(MT_TO_ALL, { t: "tf", c: CALENDAR.time, w: _d.w, l: _new });
        return;
    }
    // No place was left for it at the host's.
    if (is_array(_d[$ "b"])) {
        for (var _r = 0; _r < min(64, array_length(_d.b)); _r++) {
            var _id = is_string(_d.b[_r]) ? try_string_to_item_id(_d.b[_r]) : undefined;
            if (_id != undefined) { ARI.give_item(_id, 1, false, false, false); }
        }
    }
    if (!is_array(_d[$ "l"]) || _d[$ "c"] != CALENDAR.time || _stable == undefined || !mt_sync_state().adopted) { return; }
    // What this player has just put in is told first.
    mt_ranch_trough_scan();
    if (array_length(_d.l) != array_length(mt_ranch_trough_list(_stable))) { return; }
    for (var _k = 0; _k < array_length(_d.l); _k++) {
        if (_d.l[_k] == "" || mt_ranch_is_feed(_stable, _d.l[_k])) { mt_ranch_trough_set(_stable, _k, _d.l[_k]); }
    }
    if (_p[$ "troughs"] != undefined) { _p.troughs[$ string(_d.w)] = mt_ranch_trough_list(_stable); }
}

// Host: to a player who loaded a world that was sent a while ago.
function mt_ranch_trough_catch_up(_to, _base) {
    if (!is_struct(_base)) { return; }
    var _now = mt_ranch_troughs_now();
    var _dyns = struct_get_names(_now);
    for (var _i = 0; _i < array_length(_dyns); _i++) {
        var _was = _base[$ _dyns[_i]];
        if (_was != undefined && json_stringify(_was) == json_stringify(_now[$ _dyns[_i]])) { continue; }
        mt_send(_to, { t: "tf", c: CALENDAR.time, w: real(_dyns[_i]), l: _now[$ _dyns[_i]] });
    }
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
        mt_ranch_decor_note(_r, -1);
        mt_send(mt_is_host() ? MT_TO_ALL : MT_TO_HOST, { t: "de", r: _r, w: _now[$ _r].w, f: _now[$ _r].f });
    }
    _p.decor = _now;
}

// Host: who changed this room last. Whether that was somebody else than `_who` a
// moment ago, whose change is then still on its way to them.
function mt_ranch_decor_note(_room, _who) {
    var _p = mt_progress_state();
    if (_p[$ "decor_by"] == undefined) { _p.decor_by = {}; }
    var _was = _p.decor_by[$ _room];
    var _now = __mt_rt().frame;
    _p.decor_by[$ _room] = { who: _who, at: _now };
    return _was != undefined && _was.who != _who && _now - _was.at < 300;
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

// --- the house and the size of the farm -------------------------------------------------
// Anyone buys at Ryis' ledger. The game of who bought it shows it at once, the host
// decides: of two who bought the same step at once one gets the price back.

function mt_house_now() {
    return { s: DECOR.size_upgrade, u: DECOR.upper_floor == true ? 1 : 0, v: DECOR.variant ?? -1, x: FARM_EXPANDED == true ? 1 : 0 };
}

// Every frame: has something been bought here?
function mt_house_scan() {
    var _s = mt_sync_state();
    var _host = mt_is_host();
    if (!_host && !_s.adopted) { return; }
    var _p = mt_progress_state();
    var _was = _p[$ "house"];
    if (_was == undefined || _p[$ "house_applied"] != _s.applied) {
        // The host's world is new here: what it does not know of yet, once more.
        _p.house = mt_house_now();
        _p.house_applied = _s.applied;
        if (!_host) { mt_house_send_owed(); }
        return;
    }
    if (_was.s == DECOR.size_upgrade && _was.u == (DECOR.upper_floor == true ? 1 : 0) && _was.v == (DECOR.variant ?? -1) && _was.x == (FARM_EXPANDED == true ? 1 : 0)) { return; }
    var _now = mt_house_now();
    _p.house = _now;
    if (_host) {
        mt_send(MT_TO_ALL, { t: "hu", s: _now.s, u: _now.u, v: _now.v });
        // The new field comes with a whole world: what grows there is random.
        if (_now.x != _was.x) { _s.send_all_at = __mt_rt().frame + 60; }
        return;
    }
    if (_now.s > _was.s) { mt_house_bought("size", _now.s); }
    if (_now.u > _was.u) { mt_house_bought("upper", 1); }
    if (_now.v != _was.v) { mt_house_bought("look", _now.v); }
    if (_now.x > _was.x) { mt_house_bought("farm", 1); }
}

function mt_house_bought(_what, _level) {
    var _rt = __mt_rt();
    if (_rt[$ "house_owed"] == undefined) { _rt.house_owed = []; }
    _rt.house_count = (_rt[$ "house_count"] ?? 0) + 1;
    var _buy = { t: "hu", b: _what, l: _level, n: mt_run_id() + "-" + string(_rt.house_count) };
    array_push(_rt.house_owed, _buy);
    mt_send(MT_TO_HOST, _buy);
}

function mt_house_send_owed() {
    var _owed = __mt_rt()[$ "house_owed"] ?? [];
    for (var _i = 0; _i < array_length(_owed); _i++) { mt_send(MT_TO_HOST, _owed[_i]); }
}

// Host: a guest bought something. Whether that counts.
function mt_house_take(_d) {
    switch (_d[$ "b"]) {
        case "size":
            if (_d.l != DECOR.size_upgrade + 1 || _d.l >= HomeUpgrade.LEN) { return false; }
            mt_house_apply(_d.l, 0, undefined);
            break;
        case "upper":
            if (DECOR.upper_floor == true) { return false; }
            mt_house_apply(DECOR.size_upgrade, 1, undefined);
            break;
        case "look":
            mt_house_apply(DECOR.size_upgrade, 0, _d.l);
            return true;
        case "farm":
            if (FARM_EXPANDED == true) { return false; }
            expand_farm();
            if (CURRENT_LOCATION_ID == LocationId.Farm) {
                mt_sync_state().grid = undefined;
                __mt_rt().room_again = CURRENT_LOCATION_ID;
            }
            return true;
        default: return false;
    }
    array_push(GAME_STATS.home_upgrades, { upgrade: _d.b == "upper" ? "upper_floor" : home_upgrade_to_string(_d.l), day: total_days() });
    return true;
}

// Never smaller than it is: a step bought here can be on its way to the host still.
function mt_house_apply(_size, _upper, _look) {
    var _changed = false;
    if (is_numeric(_size) && _size > DECOR.size_upgrade && _size < HomeUpgrade.LEN && GRIDS[LocationId.PlayerHome] != undefined) {
        DECOR.apply_house_upgrade(GRIDS[LocationId.PlayerHome], _size);
        _changed = true;
    }
    if (_upper == 1 && DECOR.upper_floor != true) { DECOR.upper_floor = true; _changed = true; }
    if (is_numeric(_look) && _look >= 0 && _look < HomeVariant.LEN && _look != DECOR.variant) { DECOR.variant = _look; _changed = true; }
    if (!_changed) { return; }
    refresh_achievements([Requirement.HasHomeUpgrade, Requirement.HasUpperFloor]);
    if (CURRENT_LOCATION_ID != undefined && (is_home_location(CURRENT_LOCATION_ID) || CURRENT_LOCATION_ID == LocationId.Farm)) { __mt_rt().room_again = CURRENT_LOCATION_ID; }
}

function mt_house_on_message(_peer, _d) {
    var _rt = __mt_rt();
    if (mt_is_host()) {
        if (!is_string(_d[$ "b"]) || !is_numeric(_d[$ "l"]) || !is_string(_d[$ "n"])) { return; }
        // Sent again after a lost connection: the same answer.
        if (_rt[$ "house_done"] == undefined) { _rt.house_done = {}; }
        if (_rt.house_done[$ _d.n] == undefined) {
            mt_house_scan();        // what the host itself just bought counts first
            _rt.house_done[$ _d.n] = mt_house_take(_d);
            mt_house_scan();
        }
        mt_send(_peer.id, { t: "hu", s: DECOR.size_upgrade, u: DECOR.upper_floor == true ? 1 : 0, v: DECOR.variant ?? -1, n: _d.n, ok: _rt.house_done[$ _d.n] ? 1 : 0 });
        return;
    }
    // What this player bought a moment ago goes to the host first.
    mt_house_scan();
    var _owed = _rt[$ "house_owed"] ?? [];
    for (var _i = 0; _i < array_length(_owed); _i++) {
        if (_owed[_i].n != _d[$ "n"]) { continue; }
        if (_d[$ "ok"] != 1) { mt_house_pay_back(_owed[_i]); }
        array_delete(_owed, _i, 1);
        break;
    }
    // A look picked here and not known to the host yet stays.
    var _own_look = false;
    for (var _k = 0; _k < array_length(_owed); _k++) { if (_owed[_k].b == "look") { _own_look = true; } }
    mt_house_apply(_d[$ "s"], _d[$ "u"], _own_look ? undefined : _d[$ "v"]);
    if (mt_progress_state()[$ "house"] != undefined) { mt_progress_state().house = mt_house_now(); }
}

function mt_house_pay_back(_buy) {
    var _gold = 0;
    var _items = undefined;
    if (_buy.b == "farm") { _gold = EXPANSION_COST.gold; _items = EXPANSION_COST.items; }
    else if (_buy.b == "size" || _buy.b == "upper") {
        var _data = _buy.b == "upper" ? DECOR.upper_floor_sell_data : DECOR.sell_data[_buy.l];
        _gold = _data.gold_cost;
        _items = _data.requirements;
    }
    if (_items == undefined) { return; }
    ARI.modify_gold(_gold);
    for (var _i = 0; _i < _items.count(); _i++) {
        var _it = _items.get(_i);
        ARI.give_item(_it.item_id, _it[$ "quantity"] ?? _it[$ "count"], false, false, false);
    }
    mt_ui_toast("Somebody else had just bought that: you got the price back");
}

// The place this player is in has changed its shape: come in again, once nothing is open.
function mt_house_room_tick() {
    var _rt = __mt_rt();
    if (_rt[$ "room_again"] == undefined) { return; }
    if (_rt.room_again != CURRENT_LOCATION_ID) { _rt.room_again = undefined; return; }
    if (!mt_in_world() || PAUSE_STATUS != 0 || TAXI.itinerary != undefined || TAXI.is_traveling() || MIST.is_running()) { return; }
    if (ARI.end_of_day_status != undefined || _rt[$ "lying"] != undefined || mt_night_state().gate_open) { return; }
    _rt.room_again = undefined;
    mt_sync_enter_again();
}

function mt_ranch_on_message(_peer, _t, _d) {
    try {
        var _host = mt_is_host();
        if (!_host && _peer.id != __mt_rt().host_id) { return; }
        switch (_t) {
            case "hu": mt_house_on_message(_peer, _d); break;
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
                var _gone = find_animal(_d.i, true) == undefined;
                mt_ranch_remove(_d.i);
                if (!_host) { break; }
                // The host sold it itself, not told yet.
                if (_gone) { mt_ranch_sold(_d.i, -1); }
                if (mt_ranch_sold(_d.i, _peer.id)) { mt_send(_peer.id, { t: "ax", i: _d.i, s: 1 }); break; }
                mt_ranch_pass_on(_peer.id, _d);
                break;
            case "ax":
                if (_host) { break; }
                if (_d[$ "s"] == 1) {
                    // Somebody sold it a moment before: it is paid once.
                    var _worth = (mt_progress_state()[$ "worth"] ?? {})[$ string(_d[$ "i"])];
                    if (_worth == undefined) { break; }
                    struct_remove(mt_progress_state().worth, string(_d.i));
                    ARI.modify_gold(-min(_worth, ARI.gold));
                    mt_ui_toast("That animal was sold already: the gold for it counts once");
                    break;
                }
                // Somebody else took the last place: the animal goes back to the shop.
                var _back = _host ? undefined : mt_ranch_remove(_d[$ "i"]);
                if (_back != undefined) {
                    ARI.modify_gold(mt_ranch_price(_back));
                    mt_ui_toast("There was no room left for " + string(_back.name) + ": you got the gold back");
                }
                break;
            case "tf": mt_ranch_trough_heard(_peer, _d); break;
            case "de":
                // Not looked at yet: what the host itself just did goes out first.
                if (_host) { mt_ranch_decor_scan(); }
                if (!mt_ranch_decor_apply(_d) || !_host) { break; }
                // Two at once: the last one the host heard counts for everybody.
                if (mt_ranch_decor_note(_d.r, _peer.id)) { mt_send(MT_TO_ALL, _d); }
                else { mt_ranch_pass_on(_peer.id, _d); }
                break;
        }
    } catch (_e) {
        mmapi_warn_rate_limited("mt_ranch_msg", MT_MOD, "could not apply " + string(_t) + ": " + string(_e));
    }
}

// --- where the animals walk -----------------------------------------------------------
// The game rolls dice for every step of an animal. Of the players in a place, the game
// of the one who leads does so for all: it tells where each animal is and what it does
// (`am`), and in the other games they stay in their Idle state and are moved along. Who
// comes in listens first; when two lead, the lower number goes on. A pet, a carried
// animal, a toy and an animal called in play in the game where it happens.

#macro MT_HERD_WAIT 90
#macro MT_HERD_LOST 150

function mt_herd_state() {
    var _rt = __mt_rt();
    if (_rt[$ "herd"] == undefined) { _rt.herd = { loc: undefined, since: 0, heard: -1000, from: -1, to: {}, sent: {}, kept: {}, held: undefined, away: {} }; }
    return _rt.herd;
}

function mt_herd_tick() {
    var _rt = __mt_rt();
    var _h = mt_herd_state();
    if (!instance_exists(obj_ari) || TAXI.is_traveling()) { return; }
    var _loc = mt_location_key();
    if (_loc != _h.loc) {
        _h.loc = _loc;
        _h.since = _rt.frame;
        _h.heard = -1000;
        _h.to = {};
        _h.sent = {};
        _h.kept = {};
    }
    mt_herd_carry(_h, _loc);
    if (instance_number(obj_player_animal) == 0) { return; }
    var _others = mt_monsters_others();
    var _follow = array_length(_others) > 0 && _rt.frame - _h.heard < MT_HERD_WAIT;
    var _lead = !_follow && array_length(_others) > 0 && _rt.frame - _h.since >= MT_HERD_WAIT && !non_cutscene_pause() && _rt.frame % 6 == 0;
    var _all = get_all_animals();
    var _list = [];
    for (var _i = 0; _i < _all.count(); _i++) {
        var _a = _all.get(_i);
        var _in = _a.instance;
        if (_in == undefined || !instance_exists(_in) || _a.idx == ARI.held_animal_id) { continue; }
        var _key = string(_a.idx);
        if (_h.away[$ _key] != undefined) {
            // In somebody's arms: not standing here as well.
            if (mt_herd_keep(_h, _key, _in)) { _in.x = -1000; _in.y = -1000; }
            continue;
        }
        if (_follow) {
            var _t = _h.to[$ _key];
            if (_t != undefined && _rt.frame - _t.at < MT_HERD_LOST) { mt_herd_follow(_h, _key, _a, _in, _t); }
            else { mt_herd_let_go(_h, _key, _a, _in); }
            continue;
        }
        mt_herd_let_go(_h, _key, _a, _in);
        if (!_lead || _in.fsm.current_state_id() == AnimalState.UsingToy) { continue; }
        var _now = [_a.idx, round(_in.x * 10) / 10, round(_in.y * 10) / 10, _a.animation, _a.cardinality];
        var _was = json_stringify(_now);
        var _s = _h.sent[$ _key];
        if (_s != undefined && _s.k == _was && _rt.frame - _s.at < 30) { continue; }
        _h.sent[$ _key] = { k: _was, at: _rt.frame };
        array_push(_list, _now);
    }
    if (array_length(_list) == 0) { return; }
    for (var _o = 0; _o < array_length(_others); _o++) { mt_send(_others[_o].id, { t: "am", k: _loc, l: _list }, true); }
}

// Keeps an animal's own mind still. False: it is doing something of this game's own.
function mt_herd_keep(_h, _key, _in) {
    var _id = _in.fsm.current_state_id();
    var _st = _in.fsm.current_state();
    if (_in.fsm.next_state != undefined) { return false; }
    if (_id == AnimalState.Idle) {
        _st.timer_max = I32_MAX;
        _h.kept[$ _key] = true;
        return true;
    }
    if (_id == AnimalState.Eat || (_id == AnimalState.Wander && !_st.wander_out_of_building)
        || (_id == AnimalState.Animate && _st.cycle_count == undefined)
        || (_id == AnimalState.Pathfinding && _in.wants_to_eat != undefined)) {
        _in.fsm.change_state(AnimalState.Idle);
    }
    return false;
}

function mt_herd_follow(_h, _key, _a, _in, _t) {
    if (!mt_herd_keep(_h, _key, _in)) { return; }
    var _far = point_distance(_in.x, _in.y, _t.x, _t.y) > 48;
    _in.x = _far ? _t.x : lerp(_in.x, _t.x, 0.2);
    _in.y = _far ? _t.y : lerp(_in.y, _t.y, 0.2);
    if (_a.animation != _t.a && _a.animations().contains_key(_t.a)) {
        _in.set_sprites(_t.a);
        _in.image_index = 0;
    }
    _a.set_cardinality(_t.c);
    if (_in.can_update_location_position && _a.location_position != undefined) {
        _a.location_position.pos.x = _in.x;
        _a.location_position.pos.y = _in.y;
    }
}

// Nobody tells about it any more: it walks by itself again, from where it is.
function mt_herd_let_go(_h, _key, _a, _in) {
    if (_h.kept[$ _key] != true) { return; }
    struct_remove(_h.kept, _key);
    if (_in.x < -500 && _a.location_position != undefined) {
        _in.x = _a.location_position.pos.x;
        _in.y = _a.location_position.pos.y;
    }
    if (_in.fsm.current_state_id() == AnimalState.Idle) { _in.fsm.current_state().timer_max = _in.fsm.state_frame + 60; }
}

// The animal in this player's arms is told to all, and where it was put down.
function mt_herd_carry(_h, _loc) {
    var _rt = __mt_rt();
    var _mine = ARI.held_animal_id;
    if (_mine != undefined && (_mine != _h.held || _rt.frame % 30 == 0)) { mt_send(MT_TO_ALL, { t: "am", h: _mine }); }
    if (_h.held != undefined && _mine != _h.held) {
        var _a = find_animal(_h.held, true);
        var _in = _a == undefined ? undefined : _a.instance;
        if (_in != undefined && instance_exists(_in)) { mt_send(MT_TO_ALL, { t: "am", d: _h.held, k: _loc, x: round(_in.x), y: round(_in.y) }); }
        else { mt_send(MT_TO_ALL, { t: "am", d: _h.held }); }
    }
    _h.held = _mine;
    var _keys = struct_get_names(_h.away);
    for (var _i = 0; _i < array_length(_keys); _i++) {
        if (_rt.frame - _h.away[$ _keys[_i]] > MT_HERD_LOST) { struct_remove(_h.away, _keys[_i]); }
    }
}

function mt_herd_on_message(_peer, _d) {
    var _rt = __mt_rt();
    var _h = mt_herd_state();
    if (is_numeric(_d[$ "h"])) { _h.away[$ string(_d.h)] = _rt.frame; return; }
    if (is_numeric(_d[$ "d"])) {
        var _key = string(_d.d);
        struct_remove(_h.away, _key);
        struct_remove(_h.to, _key);
        if (!is_numeric(_d[$ "x"]) || !is_numeric(_d[$ "y"]) || _d[$ "k"] != mt_location_key()) { return; }
        var _put = find_animal(_d.d, true);
        if (_put == undefined || _put.instance == undefined || !instance_exists(_put.instance) || _put.idx == ARI.held_animal_id) { return; }
        _put.instance.x = _d.x;
        _put.instance.y = _d.y;
        return;
    }
    if (!is_array(_d[$ "l"]) || _d[$ "k"] != mt_location_key() || mt_location_key() != _h.loc) { return; }
    // Both lead: the lower number goes on. Who listens keeps to the one it hears.
    var _listens = _rt.frame - _h.heard < MT_HERD_WAIT;
    if (_listens ? (_peer.id > _h.from) : (_peer.id > _rt.self_id && _rt.frame - _h.since >= MT_HERD_WAIT && !non_cutscene_pause())) { return; }
    _h.heard = _rt.frame;
    _h.from = _peer.id;
    for (var _i = 0; _i < array_length(_d.l); _i++) {
        var _e = _d.l[_i];
        if (!is_array(_e) || array_length(_e) < 5 || !is_numeric(_e[1]) || !is_numeric(_e[2]) || !is_string(_e[3]) || !is_numeric(_e[4]) || _e[4] < 0 || _e[4] > 3) { continue; }
        _h.to[$ string(_e[0])] = { x: _e[1], y: _e[2], a: _e[3], c: _e[4], at: _rt.frame };
    }
}
