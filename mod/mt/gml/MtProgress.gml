// Mistria Together - MtProgress.gml: shared progress (museum, mine depth, animals).
// SPDX-License-Identifier: GPL-3.0-or-later
//
// Only systems whose place in the save is the world (gamedata) are shared; see
// AGENTS.md "Shared state: where it lives". Messages: mu (museum items),
// md (deepest mine floor), an (animal care state), rg/rt (town rank).

function mt_progress_state() {
    var _rt = __mt_rt();
    if (_rt[$ "progress"] == undefined) {
        _rt.progress = { depth_sent: 0, animals: {}, hearts: {}, scan_frame: 0, unlock_key: "", awarded: {}, host_unlocked: [], sent_unlocks: [], wu_seen: false };
    }
    return _rt.progress;
}

function mt_progress_reset() {
    try { mt_progress_perks_release(); } catch (_e) {}
    __mt_rt().progress = undefined;
    mt_story_reset();
    __mt_rt().couple = undefined;
}

// --- museum -------------------------------------------------------------------------------

function mt_progress_museum_list() {
    var _out = [];
    for (var _i = 0; _i < ItemId.LEN; _i++) {
        if (MUSEUM_PROGRESS[_i] == true) { array_push(_out, item_id_to_string(_i)); }
    }
    return _out;
}

// museum.donate_item event: tell everybody (the item is registered right after).
function mt_progress_on_donate(_ctx) {
    if (!mt_night_active()) { return; }
    try { mt_send(MT_TO_ALL, { t: "mu", l: [item_id_to_string(_ctx.item_id)], r: 1 }); }
    catch (_e) { mmapi_warn_rate_limited("mt_mu", MT_MOD, "museum message failed: " + string(_e)); }
}

function mt_progress_apply_museum(_list, _live = false) {
    if (!is_array(_list)) { return; }
    for (var _i = 0; _i < array_length(_list); _i++) {
        var _id = try_string_to_item_id(_list[_i]);
        if (_id != undefined && MUSEUM_PROGRESS[_id] != true) {
            register_item_to_museum(_id);
            if (_live) { mt_progress_award_set(_id); }
        }
    }
}

// A live donation by someone else may have completed a set: everyone who was
// online gets that set's reward in their own inventory, once per set.
function mt_progress_award_set(_item_id) {
    var _p = mt_progress_state();
    for (var _w = 0; _w < MuseumWing.LEN; _w++) {
        var _wing = MUSEUM_DATA.data[_w];
        var _keys = _wing.sets.keys();
        for (var _s = 0; _s < array_length(_keys); _s++) {
            var _set = _wing.sets.get(_keys[_s]);
            if (!array_contains(_set.items, _item_id)) { continue; }
            if (museum_set_progress(_w, _keys[_s]) != museum_set_size(_w, _keys[_s])) { return; }
            var _tag = string(_w) + ":" + string(_keys[_s]);
            if (_p.awarded[$ _tag] == true) { return; }
            _p.awarded[$ _tag] = true;
            var _done = 0;
            for (var _k = 0; _k < array_length(_keys); _k++) {
                var _size = museum_set_size(_w, _keys[_k]);
                if (_size == 0) { continue; }
                _done += museum_set_progress(_w, _keys[_k]) == _size;
            }
            var _rewards = _wing.rewards.get(_done - 1).entries;
            _rewards.for_each(function(reward) {
                consume_reward(reward).for_each(function(e) { ARI.give_item(e, 1, false, false); });
            });
            mt_log("museum set completed: " + string(_keys[_s]));
            return;
        }
    }
}

// --- mine depth ------------------------------------------------------------------------------

// The value is saved with the host's farm and opens the elevator, so only a
// floor that exists is taken (V11).
function mt_progress_apply_depth(_level) {
    if (!is_numeric(_level) || _level != floor(_level) || _level > DUNGEON_FLOOR_COUNT) { return; }
    if (_level > MAXIMUM_REACHED_DUNGEON_LEVEL) { MAXIMUM_REACHED_DUNGEON_LEVEL = _level; }
}

// --- animals ----------------------------------------------------------------------------------

function mt_progress_animals_scan() {
    var _p = mt_progress_state();
    // The animals of a farmhand's own save, or of its own night, are not news:
    // what the host's world changes in them is no pet or feed of this player.
    var _sy = mt_sync_state();
    if (!mt_is_host() && !_sy.adopted) { return; }
    if ((_p[$ "animals_applied"] ?? -1) != _sy.applied) {
        _p.animals_applied = _sy.applied;
        _p.animals = {};
        _p.hearts = {};
        _p.outs = {};
        _p.aired = {};
        _p.ribbons = {};
        _p.looks = {};
    }
    if (_p[$ "aired"] == undefined) { _p.aired = {}; }
    var _list = get_all_animals();
    for (var _i = 0; _i < _list.count(); _i++) {
        var _a = _list.get(_i);
        var _key = string(_a.idx);
        // Its hearts for being outside (fewer in the rain): the game gives them where
        // a player sees it on the farm, once a day.
        var _air = _a.has_been_outside == true;
        var _air_was = _p.aired[$ _key];
        _p.aired[$ _key] = _air;
        if (_air && _air_was == false) {
            // What it got, unless it was also petted or fed within this second.
            // (A scene can let it out for no points.)
            var _pts = _a.heart_points - (_p.hearts[$ _key] ?? _a.heart_points);
            if (_p.animals[$ _key] != (_a.has_been_pat ? 1 : 0) + (_a.has_eaten ? 2 : 0)) {
                _pts = fiddle_get("ranching/misc/heart_points/go_outside") * (WEATHER.is_inclement() ? -1 : 1);
            }
            if (_p.hearts[$ _key] != undefined) { _p.hearts[$ _key] += _pts; }
            mt_send(MT_TO_ALL, { t: "an", i: _a.idx, go: 1, gh: _pts });
        }
        var _now = (_a.has_been_pat ? 1 : 0) + (_a.has_eaten ? 2 : 0);
        var _was = _p.animals[$ _key];
        var _hp = _a.heart_points;
        var _hp_was = _p.hearts[$ _key] ?? _hp;
        _p.hearts[$ _key] = _hp;
        // TODO 1f: a breeding treat given here must reach the host, whose
        // new day pairs the animals. Only the setting travels: every game
        // clears it alone overnight.
        var _bw = _a[$ "breeding_with"];
        var _br = (_a[$ "ate_breeding_treat"] == true ? "1" : "0") + ":" + string(_bw);
        if (_p[$ "breed"] == undefined) { _p.breed = {}; }
        var _br_was = _p.breed[$ _key];
        _p.breed[$ _key] = _br;
        // The first look counts too: a treat given before it (the scan only
        // runs in the world, once a second) would never travel otherwise.
        // Receivers only set the same pairing again.
        if (_br != _br_was && _a[$ "ate_breeding_treat"] == true) {
            mt_send(MT_TO_ALL, { t: "an", i: _a.idx, bt: 1, bw: is_numeric(_bw) ? _bw : -1 });
        }
        // A ribbon it won at the Animal Festival, in the game of who entered it.
        if (_p[$ "ribbons"] == undefined) { _p.ribbons = {}; }
        var _ribbon = _a.festival_tier ?? -1;
        if (_p.ribbons[$ _key] != undefined && _ribbon > _p.ribbons[$ _key]) { mt_send(MT_TO_ALL, { t: "an", i: _a.idx, ft: _ribbon }); }
        _p.ribbons[$ _key] = _ribbon;
        // A new name, or something else to wear.
        if (_p[$ "looks"] == undefined) { _p.looks = {}; }
        var _look = string(_a.name) + "|" + string(_a.cosmetic);
        if (_p.looks[$ _key] != undefined && _look != _p.looks[$ _key]) { mt_send(MT_TO_ALL, { t: "an", i: _a.idx, nm: _a.name, co: _a.cosmetic ?? "" }); }
        _p.looks[$ _key] = _look;
        // Let out or brought in (the door, the Big Bell): the host's night
        // punishes an animal left outside, from where it is in the host's
        // game, and every player should see it where it is.
        if (_p[$ "outs"] == undefined) { _p.outs = {}; }
        var _out = _a.is_home() ? 0 : 1;
        var _out_was = _p.outs[$ _key];
        // One being carried counts once it is put down.
        if (_a.idx != ARI.held_animal_id) {
            _p.outs[$ _key] = _out;
            if (_out_was != undefined && _out != _out_was) {
                mt_send(MT_TO_ALL, { t: "an", i: _a.idx, o: _out });
            }
        }
        if (_was == undefined) { _p.animals[$ _key] = _now; continue; }
        if (_now != _was) {
            _p.animals[$ _key] = _now;
            // X40: the points a pet or a feed earned travel with the flag.
            // Only a gain: the nightly loss happens on every machine alone.
            var _msg = { t: "an", i: _a.idx, pat: _a.has_been_pat ? 1 : 0, eaten: _a.has_eaten ? 1 : 0 };
            if (_now > _was && _hp > _hp_was) { _msg.hp = _hp - _hp_was; }
            mt_send(MT_TO_ALL, _msg);
        }
    }
}

// ui.menu_opened: an animal bought or sold while cut off from the host would be
// undone by the next snapshot, but not its gold.
function mt_progress_guard_menus(_ctx) {
    if (mt_is_host()) { return; }
    try {
        var _m = ANCHOR.get_menu(Menu.Adoption);
        if (_m == undefined) { _m = ANCHOR.get_menu(Menu.SellAnimals); }
        if (_m != undefined && mt_sync_cut_off()) { _m.close(); }
    } catch (_e) {
        mmapi_warn_rate_limited("mt_animal_guard", MT_MOD, "could not close the animal menu: " + string(_e));
    }
}

// items.use_guard: planted or placed while cut off, it would be gone with the next
// snapshot.
function mt_progress_guard_decor(_item) {
    try {
        switch (_item.prototype[$ "use"]) {
            case ItemUse.PlantSeed: case ItemUse.PlantSapling: case ItemUse.PlantGrass:
            case ItemUse.PlaceObject: case ItemUse.PlaceTile: case ItemUse.Blueprint:
            case ItemUse.Bomb: case ItemUse.Wallpaper: case ItemUse.Flooring:
                if (mt_sync_cut_off()) { return false; }
                break;
        }
    } catch (_eu) {
        mmapi_warn_rate_limited("mt_cut_guard", MT_MOD, "could not check the item: " + string(_eu));
    }
    return true;
}

// Whether another player is in this farm building.
function mt_progress_somebody_in(_node) {
    if (_node == undefined || _node[$ "dyn_index"] == undefined) { return false; }
    var _end = ":" + string(_node.dyn_index);
    var _rt = __mt_rt();
    for (var _i = 0; _i < array_length(_rt.peer_ids); _i++) {
        var _loc = string(_rt.peers[$ string(_rt.peer_ids[_i])].loc);
        if (string_pos("dng:", _loc) == 0 && string_ends_with(_loc, _end)) { return true; }
    }
    return false;
}

// instance.created for the sign in front of a farm building: its popup offers
// "Remove building", which refunds the materials and the contents on the guest
// while the host keeps the building (X54). A guest online gets a toast instead.
function mt_progress_guard_plate(_inst) {
    try {
        var _list = _inst.interactions;
        for (var _i = 0; _i < _list.count(); _i++) {
            var _it = _list.get(_i);
            var _slot = "__mt_orig_plate_" + string(_i);
            _inst[$ _slot] = _it.callback;
            _it.callback = method({ inst: _inst, slot: _slot }, function() {
                if (mt_night_active() && mt_is_host() && mt_progress_somebody_in(self.inst[$ "node"])) {
                    mt_ui_toast("Somebody is inside that building");
                    mt_progress_state().plate_refused = (mt_progress_state()[$ "plate_refused"] ?? 0) + 1;
                    return;
                }
                if (mt_night_active() && !mt_is_host()) {
                    mt_ui_toast("Only the host can rename or remove buildings");
                    mt_progress_state().plate_refused = (mt_progress_state()[$ "plate_refused"] ?? 0) + 1;
                    return;
                }
                self.inst[$ self.slot]();
            });
        }
    } catch (_e) {
        mmapi_warn_rate_limited("mt_plate_guard", MT_MOD, "could not guard a building sign: " + string(_e));
    }
}

// A guest pressed "Build" on a construction site (X55): only the host finishes
// a building, so a site whose materials are in is sent to the host. The guest
// sees the materials in its own copy of the turn-in box; the host checks again.
// Returns true when the press was dealt with (refused or asked).
function mt_progress_guest_build(_node) {
    try {
        var _box = stable_crafting_table_node_get_turn_in_box(_node);
        var _bp = BLUEPRINT_PROTOTYPES[_box.blueprint_id];
        if (CURRENT_LOCATION_ID != LocationId.Farm || !inventory_satisfies_recipe(_bp.turn_in_box_recipe, _box.inventory)) {
            mt_ui_toast("Only the host can finish a building");
            return true;
        }
        mt_send(MT_TO_HOST, { t: "bq", g: mt_sync_grid_ref(GRID), b: _box.blueprint_id, x: _node.blueprint_top_left_x, y: _node.blueprint_top_left_y });
        mt_progress_state().build_asked = (mt_progress_state()[$ "build_asked"] ?? 0) + 1;
        mt_ui_toast("Asked the host to build it");
    } catch (_e) {
        mmapi_warn_rate_limited("mt_guest_build", MT_MOD, "could not ask the host to build: " + string(_e));
        mt_ui_toast("Only the host can finish a building");
    }
    return true;
}

// Host: a guest asks to finish the construction site whose top-left is x, y
// (message bq: g grid ref, b blueprint id, x, y). The game's "Build" button
// (GridActions/Interact.gml:356-402) is a closure inside a popup, so its steps
// are repeated here without the popup and the name prompt: drain the materials,
// remove the site, write the building. The site's removal then goes out as wd
// through the ordinary scan; the building itself is sent with the next snapshot.
// Returns "" when built, else the reason.
function mt_progress_host_build(_d) {
    try {
        var _grid = mt_sync_find_grid(_d[$ "g"]);
        if (_grid == undefined || _grid.location_id != LocationId.Farm || _grid.dyn_index != undefined) { return "not the farm"; }
        if (!is_numeric(_d[$ "x"]) || !is_numeric(_d[$ "y"]) || !is_numeric(_d[$ "b"])) { return "bad request"; }
        if (_d.b < 0 || _d.b >= Blueprint.LEN) { return "bad blueprint"; }
        var _x = floor(_d.x);
        var _y = floor(_d.y);
        var _proto = BLUEPRINT_PROTOTYPES[_d.b];
        if (_proto == undefined || _proto.building_on_finish == undefined) { return "no building"; }
        if (_x < 0 || _y < 0 || _x + _proto.size.x > _grid.dims.x || _y + _proto.size.y > _grid.dims.y) { return "out of range"; }
        // The turn-in box at its place in the blueprint, still part of this site.
        var _box = undefined;
        for (var _i = 0; _i < array_length(_proto.objects) && _box == undefined; _i++) {
            var _o = _proto.objects[_i];
            if (_o.object_id != ObjectId.TurnInBox) { continue; }
            var _ni = _grid.node_index_for_cell(_x + _o.pos.x, _y + _o.pos.y);
            var _n = _grid.node_parent[_ni];
            if (_grid.node_object_id[_ni] == ObjectId.TurnInBox && _n != undefined && _n[$ "blueprint_id"] == _d.b
                && _n[$ "blueprint_top_left_x"] == _x && _n[$ "blueprint_top_left_y"] == _y) { _box = _n; }
        }
        if (_box == undefined) { return "no site"; }
        if (!inventory_satisfies_recipe(_proto.turn_in_box_recipe, _box.inventory)) { return "materials missing"; }
        var _tln = _grid.node_parent[_grid.node_index_for_cell(_x, _y)];
        var _spawner = _tln == undefined ? undefined : try_string_to_item_id(_tln[$ "blueprint_spawner"]);
        if (_spawner == undefined) { return "no blueprint item"; }
        inventory_drain_ingredients(_proto.turn_in_box_recipe, _box.inventory);
        remove_blueprint_from_location(_grid, _x, _y, _d.b);
        var _out = _grid.write_node(_x, _y, _proto.building_on_finish, ITEM_PROTOTYPES[_spawner].blueprint.variant);
        if (_out == undefined) { mt_warn("build request: the building could not be written at " + string(_x) + "," + string(_y)); return "write failed"; }
        _out.name = local_get(NODE_PROTOTYPES[_proto.building_on_finish].name);
        global.__buildings = undefined;
        // The scan only sees this when the host stands on the farm: everybody
        // gets the building with a fresh snapshot, wherever the host is.
        mt_sync_state().send_all_at = __mt_rt().frame + 60;
        mt_log("build request: finished a building at " + string(_x) + "," + string(_y));
        return "";
    } catch (_e) {
        mmapi_warn_rate_limited("mt_host_build", MT_MOD, "could not build for a guest: " + string(_e));
        return "error";
    }
}


// Every animal as this game has it, for the host to tell later what changed since
// a world was sent (mt_progress_animals_catch_up).
function mt_progress_animals_now() {
    var _places = mt_progress_animal_places();
    var _out = {};
    var _list = get_all_animals();
    for (var _i = 0; _i < _list.count(); _i++) {
        var _a = _list.get(_i);
        var _key = string(_a.idx);
        _out[$ _key] = { i: _a.idx, pat: _a.has_been_pat ? 1 : 0, eaten: _a.has_eaten ? 1 : 0, hp: _a.heart_points, w: _places[$ _key], go: _a.has_been_outside == true ? 1 : 0,
            o: _a.is_home() ? 0 : 1, bt: _a[$ "ate_breeding_treat"] == true ? 1 : 0, bw: is_numeric(_a[$ "breeding_with"]) ? _a.breeding_with : -1, ft: _a.festival_tier ?? -1, nm: _a.name, co: _a.cosmetic ?? "" };
    }
    var _names = struct_get_names(_places);
    for (var _n = 0; _n < array_length(_names); _n++) {
        if (_out[$ _names[_n]] == undefined) { _out[$ _names[_n]] = { i: real(_names[_n]), pat: 0, eaten: 0, hp: 0, w: _places[$ _names[_n]], go: 0, o: 0, bt: 0, bw: -1, ft: -1, nm: "", co: "" }; }
    }
    return _out;
}

// Host: a world was sent to a player who loaded it only now. Pets, feeds and moves
// since then went to the world it replaced: tell them again.
function mt_progress_animals_catch_up(_to, _base) {
    var _now = mt_progress_animals_now();
    var _keys = struct_get_names(_now);
    for (var _k = 0; _k < array_length(_keys); _k++) {
        var _n = _now[$ _keys[_k]];
        var _b = _base[$ _keys[_k]];
        if (_b == undefined) { continue; }
        if (is_numeric(_n.w) && _n.w != _b.w) { mt_send(_to, { t: "dc", i: _n.i, w: _n.w }); }
        if (_n.go > _b.go) {
            var _pts = fiddle_get("ranching/misc/heart_points/go_outside") * (WEATHER.is_inclement() ? -1 : 1);
            mt_send(_to, { t: "an", i: _n.i, go: 1, gh: _pts });
            _n.hp -= _pts;
        }
        if (_n.pat > _b.pat || _n.eaten > _b.eaten) {
            var _msg = { t: "an", i: _n.i, pat: _n.pat, eaten: _n.eaten };
            // Added only where the flag is new: not to a world that has it already.
            if (_n.hp > _b.hp) { _msg.hp = _n.hp - _b.hp; }
            mt_send(_to, _msg);
        }
        if (_n.o != _b.o && _n.i != ARI.held_animal_id) { mt_send(_to, { t: "an", i: _n.i, o: _n.o }); }
        if (_n.ft > _b.ft) { mt_send(_to, { t: "an", i: _n.i, ft: _n.ft }); }
        if (_n.nm != _b.nm || _n.co != _b.co) { mt_send(_to, { t: "an", i: _n.i, nm: _n.nm, co: _n.co }); }
        if (_n.bt > _b.bt) { mt_send(_to, { t: "an", i: _n.i, bt: 1, bw: _n.bw }); }
    }
}

function mt_progress_apply_animal(_d) {
    var _a = find_animal(_d.i);
    if (_a == undefined) { return; }
    var _told = (_d[$ "pat"] == 1 ? 1 : 0) + (_d[$ "eaten"] == 1 ? 2 : 0);
    var _had = (_a.has_been_pat ? 1 : 0) + (_a.has_eaten ? 2 : 0);
    if (_d[$ "pat"] == 1) { _a.has_been_pat = true; }
    if (_d[$ "eaten"] == 1) { _a.has_eaten = true; }
    var _p = mt_progress_state();
    if (_d[$ "go"] == 1 && !_a.has_been_outside) {
        _a.has_been_outside = true;
        if (_p[$ "aired"] == undefined) { _p.aired = {}; }
        _p.aired[$ string(_d.i)] = true;
        var _gh = _d[$ "gh"];
        if (is_numeric(_gh) && abs(_gh) <= 1000) {
            var _hb = _a.heart_points;
            _a.heart_points = clamp(_a.heart_points + _gh, 0, animal_heart_level_to_points(10));
            if (_p.hearts[$ string(_d.i)] != undefined) { _p.hearts[$ string(_d.i)] += _a.heart_points - _hb; }
        }
    }
    if (is_numeric(_d[$ "ft"])) {
        _a.festival_tier = max(_a.festival_tier ?? 0, _d.ft);
        if (_p[$ "ribbons"] == undefined) { _p.ribbons = {}; }
        _p.ribbons[$ string(_d.i)] = _a.festival_tier;
    }
    if (is_string(_d[$ "nm"]) && _d.nm != "") {
        _a.name = string_copy(_d.nm, 1, 40);
        var _co = _d[$ "co"];
        if (_co == "") { _a.cosmetic = undefined; }
        else if (is_string(_co) && _a.prototype.cosmetics.contains_key(_co)) { _a.cosmetic = _co; }
        if (ARI.mount_mirroring_animal == _a.idx) { ARI.mount.cosmetic = _a.cosmetic; }
        if (_p[$ "looks"] == undefined) { _p.looks = {}; }
        _p.looks[$ string(_d.i)] = string(_a.name) + "|" + string(_a.cosmetic);
    }
    if (_d[$ "bt"] == 1) {
        _a.ate_breeding_treat = true;
        var _bw = _d[$ "bw"];
        if (is_numeric(_bw) && _bw >= 0) {
            _a.breeding_with = _bw;
            var _mate = find_animal(_bw);
            if (_mate != undefined) { _mate.breeding_with = _a.idx; }
        }
        if (_p[$ "breed"] == undefined) { _p.breed = {}; }
        var _all = get_all_animals();
        for (var _k = 0; _k < _all.count(); _k++) {
            var _x = _all.get(_k);
            _p.breed[$ string(_x.idx)] = (_x[$ "ate_breeding_treat"] == true ? "1" : "0") + ":" + string(_x[$ "breeding_with"]);
        }
    }
    var _o = _d[$ "o"];
    if (_o == 1 && _a.is_home()) {
        // As the Big Bell lets it out (obj_farm_bell send_out_the_animals).
        _a.location_position = new LocationPosition(LocationId.Farm,
            Vec2(building_send_animal_in_x(_a.stable.building), building_send_animal_in_y(_a.stable.building)));
    } else if (_o == 0 && !_a.is_home()) {
        // As the Big Bell brings it in (send_in_the_animals).
        _a.send_to_stall_point();
    }
    if (_o == 0 || _o == 1) {
        if (_p[$ "outs"] == undefined) { _p.outs = {}; }
        _p.outs[$ string(_d.i)] = _a.is_home() ? 0 : 1;
    }
    var _hp = _d[$ "hp"];
    var _key = string(_d.i);
    // Two players who pet the same animal at once each have its points already.
    if (is_numeric(_hp) && _hp > 0 && _hp <= 1000 && (_told & ~_had) != 0) {
        var _before = _a.heart_points;
        _a.heart_points = clamp(_a.heart_points + _hp, 0, animal_heart_level_to_points(10));
        if (_p.hearts[$ _key] != undefined) { _p.hearts[$ _key] += _a.heart_points - _before; }
    }
    // Only what was told: a pet of this player's own that the scan has not seen
    // yet must still be sent.
    if (_p.animals[$ _key] != undefined) { _p.animals[$ _key] = _p.animals[$ _key] | _told; }
}

// --- daycare (X43) ----------------------------------------------------------------------------
// Where each animal is: -1 in the daycare, else the dyn_index of its building.
// Every game sends its own moves (dc) and applies the others' the game's way
// (DaycareMenu.gml), so the daycare works for guests too.

function mt_progress_animal_places() {
    var _out = {};
    for (var _i = 0; _i < DAYCARE.count(); _i++) { _out[$ string(DAYCARE.get(_i).idx)] = -1; }
    var _list = get_all_animals();
    for (var _j = 0; _j < _list.count(); _j++) {
        var _a = _list.get(_j);
        if (_a[$ "stable"] != undefined) { _out[$ string(_a.idx)] = _a.stable.building.dyn_index; }
    }
    return _out;
}

function mt_progress_daycare_scan() {
    var _p = mt_progress_state();
    var _s = mt_sync_state();
    if (!mt_is_host() && !_s.adopted) { return; }
    var _now = mt_progress_animal_places();
    // A snapshot moved everything into place: take it as it is, never echo it.
    if (_p[$ "places"] == undefined || _p[$ "places_applied"] != _s.applied) {
        _p.places = _now;
        _p.places_applied = _s.applied;
        return;
    }
    mt_ranch_scan(_p.places, _now);
    var _keys = struct_get_names(_now);
    for (var _k = 0; _k < array_length(_keys); _k++) {
        var _was = _p.places[$ _keys[_k]];
        if (_was != undefined && _was != _now[$ _keys[_k]]) {
            // The host decides (Y2): a guest's move goes to the host with where the
            // animal was, and the host passes it on or answers with where it is.
            if (mt_is_host()) { mt_send(MT_TO_ALL, { t: "dc", i: real(_keys[_k]), w: _now[$ _keys[_k]] }); }
            else { mt_send(MT_TO_HOST, { t: "dc", i: real(_keys[_k]), w: _now[$ _keys[_k]], f: _was }); }
        }
    }
    _p.places = _now;
}

// Where an animal is: -1 in the daycare, else its building's dyn_index; undefined
// when this game does not have it.
function mt_progress_animal_place(_a) {
    if (DAYCARE.find_lazy(_a) != undefined) { return -1; }
    return _a[$ "stable"] == undefined ? undefined : _a.stable.building.dyn_index;
}

function mt_progress_apply_daycare(_peer, _d) {
    if (!is_numeric(_d[$ "i"]) || !is_numeric(_d[$ "w"])) { return; }
    var _rt = __mt_rt();
    var _a = find_animal(_d.i, true);
    if (_a != undefined && _a[$ "is_pet"] == true) { return; }
    if (!mt_is_host()) {
        if (_peer.id != _rt.host_id || _a == undefined) { return; }
        mt_progress_move_animal(_a, _d.w);
        return;
    }
    if (_a == undefined) { return; }
    // Host: a guest's move counts only from where the host has the animal, and
    // only if it fits; otherwise the guest is told where the animal is.
    var _cur = mt_progress_animal_place(_a);
    var _ok = (!is_numeric(_d[$ "f"]) || _d.f == _cur) && mt_progress_move_animal(_a, _d.w);
    if (!_ok) {
        if (_cur != undefined) { mt_send(_peer.id, { t: "dc", i: _d.i, w: mt_progress_animal_place(_a) ?? _cur }); }
        return;
    }
    for (var _p = 0; _p < array_length(_rt.peer_ids); _p++) {
        if (_rt.peer_ids[_p] != _peer.id) { mt_send(_rt.peer_ids[_p], { t: "dc", i: _d.i, w: _d.w }); }
    }
}

// Move an animal to w (-1 the daycare, else a building's dyn_index) the game's
// way (DaycareMenu.gml). True when it is there afterwards.
function mt_progress_move_animal(_a, _w) {
    var _from = mt_progress_animal_place(_a);
    if (_from == undefined) { return false; }
    if (_from == _w) { return true; }
    var _to = undefined;
    if (_w != -1) {
        var _bl = get_buildings();
        for (var _b = 0; _b < _bl.count() && _to == undefined; _b++) {
            var _bb = _bl.get(_b);
            if (_bb.dyn_index == _w && _bb[$ "stable"] != undefined) { _to = _bb.stable; }
        }
        if (_to == undefined || _to.availability() <= 0) { return false; }
    } else if (_a.is_incubating) {
        return false;
    }
    mt_ranch_close_menus();
    // The mover's own game drops a breeding treat; this one must not drop another.
    _a.ate_breeding_treat = false;
    if (_from == -1) { DAYCARE.remove(DAYCARE.find_lazy(_a)); } else {
        if (_a[$ "instance"] != undefined && instance_exists(_a.instance)) { instance_destroy(_a.instance); }
        _a.stable.deregister(_a);
    }
    if (_w == -1) {
        DAYCARE.push(_a);
        if (_a.idx == ARI.held_animal_id) { ARI.held_animal_id = undefined; }
    } else {
        _to.register(_a);
    }
    var _p = mt_progress_state();
    if (_p[$ "places"] != undefined) { _p.places[$ string(_a.idx)] = _w; }
    return true;
}

// --- world unlocks ------------------------------------------------------------------------------
// Bridges, repaired places and opened regions are the world mods whose
// requirements the host has met. A guest fulfils the same requirements with the
// game's own function, except the ones with a personal cost (gold, items).

function mt_progress_unlocked_list() {
    var _out = [];
    for (var _i = 0; _i < WorldMod.LEN; _i++) {
        if (world_mod_enabled(_i)) { array_push(_out, _i); }
    }
    return _out;
}

// Heart events the world mods hang on (fiddle/world_mod.toml). They are the
// player's own (DESIGN section 3): a farmhand must still be able to see them (X51).
function mt_progress_heart_scenes() {
    return ["eiland_eight_hearts", "balor_eight_hearts"];
}

// The story scenes the host has seen: a farmhand that missed them marks them as
// seen without playing them (MtStory.gml).
function mt_progress_seen_unlock_scenes() { return mt_story_seen_list(); }

function mt_progress_apply_scenes(_list) {
    if (!is_array(_list) || mt_is_host()) { return; }
    for (var _k = 0; _k < array_length(_list); _k++) {
        try { mt_story_mark_seen(_list[_k]); }
        catch (_e) { mmapi_warn_rate_limited("mt_unlock_scene", MT_MOD, "could not mark scene " + string(_list[_k]) + ": " + string(_e)); }
    }
}

// One requirement of world mod `_i`, as the game's `fulfill_requirement`, which stops
// at the first part it cannot do (`or`, `invert`) and leaves out those after it.
function mt_progress_fulfill(_r, _val, _i) {
    if (_val == undefined || (is_array(_val) && array_length(_val) == 0)) { return; }
    if (_r == Requirement.HasGold || _r == Requirement.HasItem || _r == Requirement.SuppliedItems
        || _r == Requirement.ShippedItem || _r == Requirement.ShippedTag) { return; }
    if (_r == Requirement.Invert) { return; }       // something that has not happened: nothing to do
    if (_r == Requirement.Or) {
        // Any will do: the first that does not need a scene to be playing.
        for (var _k = 0; _k < array_length(_val); _k++) {
            var _one = _val[_k];
            if (!is_array(_one) || _one[Requirement.SceneIsPlaying] != undefined) { continue; }
            for (var _j = 0; _j < array_length(_one); _j++) { mt_progress_fulfill(_j, _one[_j], _i); }
            return;
        }
        return;
    }
    if (requirement_is_alias(_r)) {
        var _parts = REQUIREMENT_ALIASES[_r];
        for (var _p = 0; _p < array_length(_parts); _p++) { mt_progress_fulfill(_p, _parts[_p], _i); }
        return;
    }
    try { fulfill_requirement(_r, _val); }
    catch (_e) { mmapi_warn_rate_limited("mt_unlock", MT_MOD, "could not unlock world mod " + string(_i) + ": " + string(_e)); }
}

function mt_progress_fulfill_mod(_i) {
    var _req = WORLD_MODS[_i].requirements;
    if (!is_array(_req)) { return; }
    var _hearts = mt_progress_heart_scenes();
    var _had = [];
    for (var _h = 0; _h < array_length(_hearts); _h++) { array_push(_had, MIST.scene_history.contains(_hearts[_h])); }
    for (var _r = 0; _r < array_length(_req); _r++) {
        mt_progress_fulfill(_r, _req[_r], _i);
    }
    // A scene the unlock marked as seen is taken back out (the area it opens
    // stays shut for this player until it sees the scene itself).
    // The same for the host, when a farmhand's scene opened it.
    {
        for (var _h2 = 0; _h2 < array_length(_hearts); _h2++) {
            if (!_had[_h2] && MIST.scene_history.contains(_hearts[_h2])) { MIST.scene_history.remove(_hearts[_h2]); }
        }
    }
}

function mt_progress_apply_unlocks(_list) {
    if (!is_array(_list)) { return; }
    var _market = requirements_pass(Requirement.SaturdayMarketUnlocked);
    for (var _k = 0; _k < array_length(_list); _k++) {
        var _i = _list[_k];
        if (is_numeric(_i) && _i >= 0 && _i < WorldMod.LEN && !world_mod_enabled(_i)) { mt_progress_fulfill_mod(_i); }
    }
    // A farmhand who joins on a Saturday learns only here that there is a market.
    if (!_market && !mt_is_host() && CURRENT_LOCATION_ID != LocationId.Town && requirements_pass(Requirement.SaturdayMarketUnlocked)) {
        SATURDAY_MARKET.on_new_day(undefined);
    }
}

// --- the beach fish trap ------------------------------------------------------------------------
// One trap for everybody (DESIGN section 3): its state is two globals, saved
// with the world. Whoever baits or empties it tells the others at once.

function mt_progress_fish_trap_key() {
    return string(FISH_TRAP_TIMESTAMP) + "|" + string(FISH_TRAP_RARITY);
}

function mt_progress_fish_trap_msg() {
    return { t: "ft", ts: FISH_TRAP_TIMESTAMP ?? -1, r: is_string(FISH_TRAP_RARITY) ? FISH_TRAP_RARITY : "" };
}

function mt_progress_fish_trap_tick() {
    var _p = mt_progress_state();
    var _key = mt_progress_fish_trap_key();
    var _last = _p[$ "ft_key"];
    _p.ft_key = _key;
    if (_last != undefined && _last != _key) { mt_send(MT_TO_ALL, mt_progress_fish_trap_msg()); }
}

function mt_progress_apply_fish_trap(_d) {
    var _ts = _d[$ "ts"];
    var _r = _d[$ "r"];
    if (!is_numeric(_ts) || !is_string(_r)) { return; }
    FISH_TRAP_TIMESTAMP = _ts < 0 ? undefined : _ts;
    FISH_TRAP_RARITY = _r == "" ? undefined : _r;
    mt_progress_state().ft_key = mt_progress_fish_trap_key();
}

// --- what the game takes out of every chest --------------------------------------------------
// A proposal removes every engagement ring in the world, and the morning of the
// Spring and the Harvest Festival every flower or berry that counts for it
// (`remove_item_from_world`), chests included. In a shared chest they may be the
// other player's: they are put back. The player's own bag loses them as in a solo
// game, and for the festival the chests count for everyone (DESIGN.md section 3).
// Runs before the chest scan (`mt_sync_tick`), so the drained chests are never sent.

function mt_progress_ring_items() {
    return [ItemId.EngagementRing, string_to_item_id("breath_of_spring"), string_to_item_id("queen_berry")];
}

// Changes when the game has just taken them.
function mt_progress_ring_mark() {
    var _mark = string(ARI.proposal_date);
    var _quests = ["the_spring_festival", "the_harvest_festival"];
    for (var _i = 0; _i < 2; _i++) {
        _mark += "|" + (QUEST_LOG.active.contains_key(_quests[_i]) ? string(QUEST_LOG.active.get(_quests[_i]).current_stage) : "-");
    }
    return _mark;
}

// What this chest holds of them now, in place of what was known.
function mt_progress_ring_note(_node) {
    var _p = mt_progress_state();
    if (_p[$ "rings"] == undefined) { _p.rings = []; }
    for (var _r = array_length(_p.rings) - 1; _r >= 0; _r--) { if (_p.rings[_r].node == _node) { array_delete(_p.rings, _r, 1); } }
    var _items = mt_progress_ring_items();
    // One look at each slot; nearly every chest holds none of them.
    var _any = false;
    var _slots = _node.inventory.slots;
    for (var _k = _node.inventory.size() - 1; _k >= 0; _k--) {
        var _it = _slots.get(_k).item;
        if (_it == undefined) { continue; }
        var _id = _it.item_id;
        if (_id == _items[0] || _id == _items[1] || _id == _items[2]) { _any = true; break; }
    }
    if (!_any) { return; }
    for (var _j = 0; _j < array_length(_items); _j++) {
        var _n = _node.inventory.item_id_quantity(_items[_j]);
        if (_n > 0) { array_push(_p.rings, { node: _node, item: _items[_j], n: _n }); }
    }
}

// Every chest once a second, a few in each frame: all at once took 8 ms on a big farm.
// One that a remote change replaced is noted at once (mt_progress_ring_new).
function mt_progress_ring_record() {
    var _p = mt_progress_state();
    var _count = STORAGE_NODES.count();
    var _at = _p[$ "ring_pass"] ?? 0;
    var _end = min(_count, _at + max(1, ceil(_count / 60)));
    for (var _i = _at; _i < _end; _i++) { mt_progress_ring_note(STORAGE_NODES.get(_i)); }
    _p.ring_pass = _end;
    if (_end < _count) { return; }
    _p.ring_pass = 0;
    if (_p[$ "rings"] == undefined) { return; }
    // Those of chests that are gone.
    for (var _r = array_length(_p.rings) - 1; _r >= 0; _r--) {
        if (STORAGE_NODES.find_lazy(_p.rings[_r].node) == undefined) { array_delete(_p.rings, _r, 1); }
    }
}

// The chest rooted here has just been made anew, or one on it (the newest come last).
function mt_progress_ring_new(_grid, _x, _y) {
    for (var _i = max(0, STORAGE_NODES.count() - 4); _i < STORAGE_NODES.count(); _i++) { mt_progress_ring_note(STORAGE_NODES.get(_i)); }
    var _c = mt_sync_find_by_root(_grid, _x, _y);
    if (_c != undefined && STORAGE_NODES.find_lazy(_grid.node_parent[_c]) != undefined) { mt_progress_ring_note(_grid.node_parent[_c]); }
}

function mt_progress_ring_tick() {
    var _p = mt_progress_state();
    var _mark = mt_progress_ring_mark();
    var _was = _p[$ "ring_mark"];
    _p.ring_mark = _mark;
    var _saved = _p[$ "rings"];
    if (_was == _mark || _saved == undefined) {
        mt_progress_ring_record();
        return;
    }
    _p.rings = undefined;
    _p.ring_pass = undefined;
    var _back = 0;
    for (var _k = 0; _k < array_length(_saved); _k++) {
        var _e = _saved[_k];
        var _miss = _e.n - _e.node.inventory.item_id_quantity(_e.item);
        if (_miss > 0) { _e.node.inventory.add(_e.item, _miss); _back += _miss; }
    }
    if (_back > 0) { mt_log("put " + string(_back) + " item(s) the game had taken back into shared chests"); }
}

// --- plumbing ---------------------------------------------------------------------------------

function mt_progress_tick() {
    var _rt = __mt_rt();
    var _p = mt_progress_state();
    if (mt_night_active() && mt_in_world()) {
        try { mt_progress_ring_tick(); }
        catch (_er) { mmapi_warn_rate_limited("mt_rings", MT_MOD, "ring guard failed: " + string(_er)); }
        try { mt_progress_fish_trap_tick(); }
        catch (_ef) { mmapi_warn_rate_limited("mt_fish_trap", MT_MOD, "fish trap scan failed: " + string(_ef)); }
    }
    if (!mt_night_active()) {
        // What lay in the chests is not known any more once somebody plays alone.
        _p.rings = undefined;
        _p.ring_mark = undefined;
        _p.ring_pass = undefined;
        _p.house = undefined;
        return;
    }
    try { mt_house_scan(); mt_house_room_tick(); }
    catch (_eh) { mmapi_warn_rate_limited("mt_house", MT_MOD, "house scan failed: " + string(_eh)); }
    if (_rt.frame % 15 == 4) {
        try { mt_ranch_trough_scan(); }
        catch (_et) { mmapi_warn_rate_limited("mt_trough", MT_MOD, "trough scan failed: " + string(_et)); }
    }
    // Once a second each, not all in the same frame.
    var _turn = _rt.frame % 60;
    if (_turn != 7 && _turn != 22 && _turn != 37 && _turn != 52) { return; }
    try {
        if (_turn == 22) { mt_progress_daycare_scan(); mt_ranch_decor_scan(); return; }
        if (_turn == 37) {
            mt_progress_rank_tick();
            mt_progress_perks_tick();
            mt_progress_marriage_tick();
            return;
        }
        if (_turn == 52) { mt_progress_unlocks_tick(); return; }
        if (MAXIMUM_REACHED_DUNGEON_LEVEL > _p.depth_sent) {
            _p.depth_sent = MAXIMUM_REACHED_DUNGEON_LEVEL;
            mt_send(MT_TO_ALL, { t: "md", l: MAXIMUM_REACHED_DUNGEON_LEVEL });
        }
        mt_progress_animals_scan();
        // The museum only grows: a guest that donated while it was offline
        // tells everybody once the world is in place (X35).
        if (!mt_is_host() && !(_p[$ "museum_sent"] ?? false) && mt_sync_state().adopted) {
            _p.museum_sent = true;
            var _mine = mt_progress_museum_list();
            if (array_length(_mine) > 0) { mt_send(MT_TO_ALL, { t: "mu", l: _mine, r: 1 }); }      // new to them: given while cut off, so a finished set rewards them
        }
    } catch (_e) {
        mmapi_warn_rate_limited("mt_progress", MT_MOD, "progress scan failed: " + string(_e));
    }
}

// Repairs, bridges and other world mods, both ways.
function mt_progress_unlocks_tick() {
    var _p = mt_progress_state();
        if (!mt_is_host()) {
            // X36: a repair or bridge a guest paid for goes to the host, which
            // takes the union and tells everybody.
            var _mine = mt_progress_unlocked_list();
            var _new = [];
            for (var _q = 0; _q < array_length(_mine); _q++) {
                var _wi = _mine[_q];
                if (!array_contains(_p.host_unlocked, _wi) && !array_contains(_p.sent_unlocks, _wi)) { array_push(_new, _wi); }
            }
            // Only once the host's own list is known: before that, everything looks new.
            if (array_length(_new) > 0 && _p.wu_seen && mt_sync_state().adopted) {
                for (var _q = 0; _q < array_length(_new); _q++) { array_push(_p.sent_unlocks, _new[_q]); }
                mt_send(MT_TO_HOST, { t: "wg", l: _new });
            }
        }
        if (mt_is_host()) {
            var _u = mt_progress_unlocked_list();
            var _sc = mt_progress_seen_unlock_scenes();
            var _key = json_stringify(_u) + json_stringify(_sc);
            if (_key != _p.unlock_key) {
                _p.unlock_key = _key;
                mt_send(MT_TO_ALL, { t: "wu", l: _u, sc: _sc });
            }
        }
}

// Host: a newcomer (and every morning) gets the whole picture.
function mt_progress_send_all(_to) {
    if (!mt_is_host()) { return; }
    try {
        mt_send(_to, { t: "mu", l: mt_progress_museum_list() });
        mt_send(_to, { t: "md", l: MAXIMUM_REACHED_DUNGEON_LEVEL });
        mt_send(_to, { t: "wu", l: mt_progress_unlocked_list(), sc: mt_progress_seen_unlock_scenes() });
        mt_send(_to, mt_progress_fish_trap_msg());
        mt_story_send_all(_to);
        mt_couple_tell(_to);
        if (mt_progress_rank_shared()) { mt_send(_to, { t: "rt", r: mt_progress_rank_effective() }); }
    } catch (_e) {
        mmapi_warn_rate_limited("mt_progress_all", MT_MOD, "progress snapshot failed: " + string(_e));
    }
}

function mt_progress_on_message(_peer, _t, _d) {
    try {
        var _hold = mt_progress_state()[$ "dev_held"];
        if (is_array(_hold)) { array_push(_hold, [_peer, _t, _d]); return; }
        switch (_t) {
            case "mu": mt_progress_apply_museum(_d[$ "l"], _d[$ "r"] == 1); break;
            case "md": mt_progress_apply_depth(_d[$ "l"]); break;
            case "wu":
                if (_peer.id == __mt_rt().host_id) {
                    mt_progress_state().host_unlocked = is_array(_d[$ "l"]) ? _d.l : [];
                    mt_progress_state().wu_seen = true;
                    mt_progress_apply_unlocks(_d[$ "l"]);
                    mt_progress_apply_scenes(_d[$ "sc"]);
                }
                break;
            case "wg": if (mt_is_host()) { mt_progress_apply_unlocks(_d[$ "l"]); } break;
            case "ft": mt_progress_apply_fish_trap(_d); break;
            case "bq":
                if (mt_is_host()) {
                    var _why = mt_progress_host_build(_d);
                    if (_why != "") { mt_send(_peer.id, { t: "bn", r: _why }); }
                }
                break;
            case "bn":
                // Y1: the host could not finish the building this guest asked for.
                if (_peer.id == __mt_rt().host_id && is_string(_d[$ "r"])) {
                    var _ps = mt_progress_state();
                    _ps.build_refused = (_ps[$ "build_refused"] ?? 0) + 1;
                    _ps.build_reason = _d.r;
                    mt_ui_toast(_d.r == "materials missing" ? "The host could not build it: the materials are not all in" : "The host could not build it");
                }
                break;
            case "an": mt_progress_apply_animal(_d); break;
            case "dc": mt_progress_apply_daycare(_peer, _d); break;
            case "ch": mt_chat_receive(_peer, _d); break;
            case "pp": mt_pet_stroked(); break;
            case "ms":
                if (is_array(_d[$ "n"])) { _peer.taken = _d.n; }
                if (is_array(_d[$ "o"])) { _peer.taken_off = _d.o; }
                if (mt_is_host()) {
                    // The player is back (or new): their own list counts again.
                    var _lt = mt_progress_state()[$ "left_taken"];
                    if (_lt != undefined && _lt[$ mt_progress_peer_key(_peer)] != undefined) {
                        struct_remove(_lt, mt_progress_peer_key(_peer));
                        mt_progress_state().taken_sent = "";
                    }
                }
                break;
            case "pk": if (mt_is_host() && is_array(_d[$ "p"])) { mt_progress_peer_perks()[$ string(_peer.id)] = _d.p; } break;
            case "rg": if (mt_is_host()) { mt_progress_rank_from_guest(_peer, _d); } break;
            case "ra":
                if (_peer.id == __mt_rt().host_id && is_numeric(_d[$ "x"]) && is_numeric(_d[$ "d"]) && is_array(_d[$ "v"]) && is_array(_d[$ "c"])) {
                    mt_progress_state().ranch_host = { d: _d.d, x: clamp(_d.x, 0, 100000), v: _d.v, c: _d.c };
                    mt_progress_ranch_exchange();
                }
                break;
            case "rt":
                if (_peer.id == __mt_rt().host_id && is_numeric(_d[$ "r"])) {
                    var _pr = mt_progress_state();
                    _pr.rank_total = _d.r;
                    if (_d[$ "k"] == 1) { _pr.rank_wait = false; __mt_rt().rank_owed = undefined; }
                }
                break;
        }
    } catch (_e) {
        mmapi_warn_rate_limited("mt_progress_msg", MT_MOD, "could not apply " + string(_t) + ": " + string(_e));
    }
}

// --- town rank (DESIGN.md section 3) -----------------------------------------------

// The host keeps one town rank for the farm unless it chose separate ranks.
function mt_progress_rank_shared() {
    return mt_is_host() && mt_farm_state()[$ "rank_separate"] != true;
}

// This player's renown with what the coming morning adds.
function mt_progress_rank_effective() {
    return ARI.renown + ARI.pending_renown_entries.sum_with(renown_entry_value);
}

// What this game gave its player today apart from the shipping bin, which
// every game sells and counts itself.
function mt_progress_rank_own_gain() {
    var _sum = 0;
    var _n = ARI.pending_renown_entries.count();
    for (var _i = 0; _i < _n; _i++) {
        var _e = ARI.pending_renown_entries.get(_i);
        if (_e.type != RenownEntryType.Gold) { _sum += renown_entry_value(_e); }
    }
    return _sum;
}

// Raise this player's renown to `_to` the game's way (rank rewards, rank
// quests). Never lowers it.
function mt_progress_rank_raise(_to) {
    var _gap = floor(_to - mt_progress_rank_effective());
    if (_gap < 1) { return 0; }
    ARI.modify_renown(_gap);
    var _p = mt_progress_state();
    _p.rank_raised = (_p[$ "rank_raised"] ?? 0) + _gap;
    return _gap;
}

// Host: a guest's day of renown (`r`). A joining farmhand's own rank does not
// raise the farm (DESIGN section 3).
function mt_progress_rank_from_guest(_peer, _d) {
    var _p = mt_progress_state();
    if (!mt_progress_rank_shared()) {
        // Separate ranks: still confirm, so the guest does not wait.
        if (is_numeric(_d[$ "r"])) { mt_send(_peer.id, { t: "rt", r: -1, k: 1 }); }
        return;
    }
    if (is_numeric(_d[$ "r"])) {
        if (!is_array(_p[$ "rank_ack"])) { _p.rank_ack = []; }
        array_push(_p.rank_ack, _peer.id);
        // Sent again after a lost connection: once is enough.
        var _fh = mt_money_state().peer_fhid[$ string(_peer.id)];
        if (_fh != undefined && is_numeric(_d[$ "d"])) {
            if (__mt_rt()[$ "rank_got"] == undefined) { __mt_rt().rank_got = {}; }
            if (__mt_rt().rank_got[$ _fh] == _d.d) { return; }
            __mt_rt().rank_got[$ _fh] = _d.d;
        }
    }
    if (is_numeric(_d[$ "r"]) && _d.r > 0) { _p.rank_in = (_p[$ "rank_in"] ?? 0) + _d.r; }
}

// ui.menu_opened: a guest reports its day when the overnight summary opens
// (its renown entries are all in by then; the world tick does not run during
// the summary).
function mt_progress_rank_on_menu(_ctx) {
    if (!mt_night_active() || mt_is_host() || ARI == undefined) { return; }
    try {
        if (ANCHOR.get_menu(Menu.Eod) == undefined) { return; }
        var _p = mt_progress_state();
        var _day = total_days();
        if ((_p[$ "rank_day"] ?? -1) == _day) { return; }
        _p.rank_day = _day;
        var _gain = mt_progress_rank_own_gain();
        // Until the host confirms it added this, its total may not hold it yet.
        if (_gain > 0) {
            _p.rank_wait = true;
            // Kept until the host confirms it, also over a lost connection.
            __mt_rt().rank_owed = { t: "rg", r: _gain, d: _day };
            if (__mt_rt()[$ "dev_lose_rank"] == true) { __mt_rt().dev_lose_rank = undefined; return; }
            mt_send(MT_TO_HOST, __mt_rt().rank_owed);
        }
    } catch (_e) {
        mmapi_warn_rate_limited("mt_rank_report", MT_MOD, "town rank report failed: " + string(_e));
    }
}

// Every second: the host adds what guests reported and tells everybody the
// total; a guest catches up to the total (it reports its day when the summary
// opens, mt_progress_rank_on_menu).
// Nothing changes the renown while a summary shows it.
function mt_progress_rank_tick() {
    if (ARI == undefined) { return; }
    var _p = mt_progress_state();
    var _summary = ARI.end_of_day_sequence == true;
    if (mt_is_host()) {
        if (!mt_progress_rank_shared() || _summary) { return; }
        var _in = _p[$ "rank_in"] ?? 0;
        if (_in > 0) { _p.rank_in = 0; ARI.modify_renown(_in); }
        var _eff = mt_progress_rank_effective();
        // A guest's report is in the total from here on: tell it so (`k`).
        var _ack = _p[$ "rank_ack"] ?? [];
        _p.rank_ack = [];
        for (var _a = 0; _a < array_length(_ack); _a++) { mt_send(_ack[_a], { t: "rt", r: _eff, k: 1 }); }
        if (_eff != (_p[$ "rank_sent"] ?? -1)) {
            _p.rank_sent = _eff;
            mt_send(MT_TO_ALL, { t: "rt", r: _eff });
        }
        return;
    }
    if (_summary) { return; }
    if (__mt_rt()[$ "rank_owed"] != undefined && !(_p[$ "rank_wait"] ?? false) && mt_sync_state().adopted) {
        _p.rank_wait = true;
        mt_send(MT_TO_HOST, __mt_rt().rank_owed);
    }
    var _total = _p[$ "rank_total"];
    if (!is_numeric(_total) || _total < 0 || (_p[$ "rank_wait"] ?? false) || !mt_sync_state().adopted) { return; }
    var _gap = mt_progress_rank_raise(_total);
    if (_gap > 0) { mt_log("town rank: +" + string(_gap) + " renown from the farm"); }
}

function mt_progress_dev_state() {
    var _items = 0;
    for (var _i = 0; _i < ItemId.LEN; _i++) { if (MUSEUM_PROGRESS[_i] == true) { _items += 1; } }
    var _p = mt_progress_state();
    // The animal places are known: a move from here on is sent (before the
    // first look after a snapshot, it is taken as the snapshot's).
    var _ready = _p[$ "places"] != undefined && _p[$ "places_applied"] == mt_sync_state().applied;
    return { museum: _items, depth: MAXIMUM_REACHED_DUNGEON_LEVEL, mines: mt_mines_enabled(), seed: mt_world_state().mine_seed, places_ready: _ready };
}


// --- night perks of every player (decision 5) -----------------------------------------------
// The shared animals and the farm's debris are handled in the host's new day,
// which reads only the host's perks. A farmhand sends its ranching perks (`pk`);
// while the host's summary shows, the host holds the ones any player has, and
// gives its own back when the new day is done (`mt_progress_perks_release`).

function mt_progress_night_perks() {
    return [Perk.BarnyardBounty, Perk.BarnyardBountyTwo, Perk.BarnyardBountyThree, Perk.CloseBond, Perk.CloseBondTwo,
        Perk.CurrencyOfCareTwo, Perk.Eggstra, Perk.GeminiSeason, Perk.DeliberateDebris, Perk.DeliberateDebrisTwo];
}

function mt_progress_peer_perks() {
    var _p = mt_progress_state();
    if (_p[$ "peer_perks"] == undefined) { _p.peer_perks = {}; }
    return _p.peer_perks;
}

// Guest: tell the host which of the perks above this player has, when it changes.
function mt_progress_perks_tick() {
    if (mt_is_host() || ARI == undefined) { return; }
    var _p = mt_progress_state();
    var _list = mt_progress_night_perks();
    var _have = [];
    for (var _i = 0; _i < array_length(_list); _i++) { if (ARI.perk_active(_list[_i])) { array_push(_have, _list[_i]); } }
    var _key = json_stringify(_have);
    if (_key == (_p[$ "perks_sent"] ?? "") || !mt_sync_state().adopted) { return; }
    _p.perks_sent = _key;
    mt_send(MT_TO_HOST, { t: "pk", p: _have });
}

// Host: the overnight summary opened; hold every online player's perks.
function mt_progress_perks_hold() {
    if (!mt_is_host() || ARI == undefined) { return; }
    var _p = mt_progress_state();
    if (is_struct(_p[$ "perks_held"])) { return; }
    var _rt = __mt_rt();
    var _held = {};
    var _all = mt_progress_peer_perks();
    for (var _i = 0; _i < array_length(_rt.peer_ids); _i++) {
        var _theirs = _all[$ string(_rt.peer_ids[_i])];
        if (!is_array(_theirs)) { continue; }
        for (var _j = 0; _j < array_length(_theirs); _j++) {
            var _perk = _theirs[_j];
            if (!is_numeric(_perk) || _perk < 0 || _perk >= Perk.LEN || ARI.perks[_perk] == true) { continue; }
            _held[$ string(_perk)] = { had: ARI.perks_active[_perk] };
            ARI.perks[_perk] = true;
            ARI.perks_active[_perk] = true;
        }
    }
    _p.perks_held = _held;
}

// Host: the new day is done (and before any save): the host's own perks again.
function mt_progress_perks_release() {
    var _p = mt_progress_state();
    var _held = _p[$ "perks_held"];
    if (!is_struct(_held) || ARI == undefined) { return; }
    var _names = struct_get_names(_held);
    for (var _i = 0; _i < array_length(_names); _i++) {
        var _perk = real(_names[_i]);
        ARI.perks[_perk] = false;
        ARI.perks_active[_perk] = _held[$ _names[_i]].had;
    }
    _p.perks_held = undefined;
}

// --- what the animals' night brings a player ----------------------------------------------
// Hearts gained overnight, pairs and newborns give Ranching experience and their coats
// (Animal.gml, Stable.gml). Every game works that night out for itself, and the farmhand's
// goes another way than the host's, whose animals count. So everyone online gets what the
// host's night gave (`ra`) in place of its own.

function mt_progress_ranch_now() {
    var _out = { x: ARI.skill_xp[Skill.Ranching], v: [], c: [] };
    for (var _i = 0; _i < AnimalKind.LEN; _i++) {
        array_push(_out.v, ARI.animal_variant_unlocks[_i].keys());
        array_push(_out.c, ARI.animal_cosmetic_unlocks[_i].keys());
    }
    return _out;
}

// What came to `_now` since `_was`: { x: experience, v: [[kind, coat]], c: [[kind, dress]] }.
function mt_progress_ranch_gain(_was, _now) {
    var _out = { x: _now.x - _was.x, v: [], c: [] };
    for (var _i = 0; _i < array_length(_now.v); _i++) {
        for (var _k = 0; _k < array_length(_now.v[_i]); _k++) { if (!array_contains(_was.v[_i], _now.v[_i][_k])) { array_push(_out.v, [_i, _now.v[_i][_k]]); } }
        for (var _j = 0; _j < array_length(_now.c[_i]); _j++) { if (!array_contains(_was.c[_i], _now.c[_i][_j])) { array_push(_out.c, [_i, _now.c[_i][_j]]); } }
    }
    return _out;
}

// The new day is made: the host tells what its night gave, a guest keeps its own for the exchange.
function mt_progress_ranch_morning() {
    var _p = mt_progress_state();
    var _was = _p[$ "ranch_before"];
    _p.ranch_before = undefined;
    if (_was == undefined || ARI == undefined) { return; }
    var _gain = mt_progress_ranch_gain(_was, mt_progress_ranch_now());
    if (mt_is_host()) {
        mt_send(MT_TO_ALL, { t: "ra", d: CALENDAR.time, x: _gain.x, v: _gain.v, c: _gain.c });
        return;
    }
    _gain.d = CALENDAR.time;
    _p.ranch_own = _gain;
    mt_progress_ranch_exchange();
}

function mt_progress_ranch_exchange() {
    var _p = mt_progress_state();
    var _own = _p[$ "ranch_own"];
    var _host = _p[$ "ranch_host"];
    if (_own == undefined || _host == undefined || _own.d != _host.d || ARI == undefined) { return; }
    _p.ranch_own = undefined;
    _p.ranch_host = undefined;
    for (var _i = 0; _i < array_length(_own.v); _i++) { ARI.animal_variant_unlocks[_own.v[_i][0]].remove(_own.v[_i][1]); }
    for (var _j = 0; _j < array_length(_own.c); _j++) { ARI.animal_cosmetic_unlocks[_own.c[_j][0]].remove(_own.c[_j][1]); }
    mt_progress_ranch_unlock(_host.v, "variants", ARI.animal_variant_unlocks);
    mt_progress_ranch_unlock(_host.c, "cosmetics", ARI.animal_cosmetic_unlocks);
    var _more = _host.x - _own.x;
    if (_more > 0) { ARI.gain_xp(Skill.Ranching, _more, true); }
    else { ARI.skill_xp[Skill.Ranching] = max(0, ARI.skill_xp[Skill.Ranching] + _more); }
}

// Only what this game knows, too: an unknown coat would stop the shop.
function mt_progress_ranch_unlock(_list, _of, _into) {
    for (var _i = 0; _i < array_length(_list); _i++) {
        var _e = _list[_i];
        if (!is_array(_e) || array_length(_e) != 2 || !is_numeric(_e[0]) || !is_string(_e[1]) || _e[0] < 0 || _e[0] >= AnimalKind.LEN) { continue; }
        if (ANIMAL_PROTOTYPES[_e[0]][$ _of].contains_key(_e[1])) { _into[_e[0]].insert(_e[1]); }
    }
}

function mt_progress_perks_on_menu(_ctx) {
    if (!mt_night_active() || ARI == undefined) { return; }
    try {
        var _pr = mt_progress_state();
        if (_pr[$ "ranch_before"] == undefined && ANCHOR.get_menu(Menu.Eod) != undefined) { _pr.ranch_before = mt_progress_ranch_now(); }
    } catch (_er) { mmapi_warn_rate_limited("mt_ranch_before", MT_MOD, "ranching before the night: " + string(_er)); }
    if (!mt_is_host()) { return; }
    try {
        if (ANCHOR.get_menu(Menu.Eod) != undefined) { mt_progress_perks_hold(); }
    } catch (_e) {
        mmapi_warn_rate_limited("mt_perks_hold", MT_MOD, "night perks failed: " + string(_e));
    }
}


// --- one player per townsperson (decision 2) ---------------------------------------------------
// Each game keeps its own townsfolk, so nothing stopped two players from
// marrying the same one. Every player sends the townspeople they are engaged
// or married to (`ms`); the romance choice in a conversation is locked for
// someone another online player has (the game's `dialogue.romance_prompt_guard`).

function mt_progress_marriage_tick() {
    if (ARI == undefined) { return; }
    var _p = mt_progress_state();
    var _mine = [];
    for (var _i = 0; _i < NpcId.LEN; _i++) {
        var _n = NPCS[_i];
        if (_n != undefined && (_n.is_spouse() || _n.is_fiance())) { array_push(_mine, _i); }
    }
    var _off = mt_is_host() ? mt_progress_left_taken() : [];
    var _key = json_stringify([_mine, _off]);
    if (_key == (_p[$ "taken_sent"] ?? "[[],[]]")) { return; }
    _p.taken_sent = _key;
    mt_send(MT_TO_ALL, { t: "ms", n: _mine, o: _off });
}

// Townspeople a player who has since left was engaged or married to (kept by
// the host for the session, told to the others in `ms` field `o`).
function mt_progress_left_taken() {
    var _all = [];
    var _m = mt_progress_state();
    var _l = _m[$ "left_taken"];
    if (_l == undefined) { return _all; }
    var _names = struct_get_names(_l);
    for (var _i = 0; _i < array_length(_names); _i++) {
        var _a = _l[$ _names[_i]];
        for (var _j = 0; _j < array_length(_a); _j++) {
            var _dup = false;
            for (var _k = 0; _k < array_length(_all); _k++) { if (_all[_k] == _a[_j]) { _dup = true; } }
            if (!_dup) { array_push(_all, _a[_j]); }
        }
    }
    array_sort(_all, true);
    return _all;
}

// Not by name: two players may have the same.
function mt_progress_peer_key(_peer) {
    return _peer[$ "fhkey"] ?? string(_peer.name);
}

function mt_progress_on_leave(_peer) {
    if (!mt_is_host() || _peer == undefined) { return; }
    var _t = _peer[$ "taken"];
    if (!is_array(_t) || array_length(_t) == 0) { return; }
    var _p = mt_progress_state();
    if (_p[$ "left_taken"] == undefined) { _p.left_taken = {}; }
    _p.left_taken[$ mt_progress_peer_key(_peer)] = _t;
}

function mt_progress_guard_romance(_ctx) {
    try { if (mt_couple_spoken_for()) { return false; } }      // engaged or married to a player
    catch (_ec) { mmapi_warn_rate_limited("mt_couple_guard", MT_MOD, "couple check failed: " + string(_ec)); }
    if (!mt_night_active() && !(__mt_rt().online && array_length(mt_progress_left_taken()) > 0)) { return true; }
    try {
        var _npc = is_struct(_ctx) ? _ctx[$ "npc_id"] : undefined;
        if (_npc == undefined) { return true; }
        var _rt = __mt_rt();
        for (var _i = 0; _i < array_length(_rt.peer_ids); _i++) {
            var _peer = _rt.peers[$ string(_rt.peer_ids[_i])];
            if (_peer == undefined) { continue; }
            var _t = _peer[$ "taken"];
            if (is_array(_t) && array_contains(_t, _npc)) { return false; }
            var _o = _peer[$ "taken_off"];
            if (is_array(_o) && array_contains(_o, _npc)) { return false; }
        }
        if (array_contains(mt_progress_left_taken(), _npc)) { return false; }
    } catch (_e) {
        mmapi_warn_rate_limited("mt_romance_guard", MT_MOD, "romance guard failed: " + string(_e));
    }
    return true;
}


// --- text chat (decision 6) ---------------------------------------------------------------------
// A line from the Multiplayer panel (in the journal): shown to everyone as a toast and kept
// (the last five) in the panel.

function mt_chat_log() {
    var _p = mt_progress_state();
    if (_p[$ "chat"] == undefined) { _p.chat = []; }
    return _p.chat;
}

function mt_chat_add(_name, _text) {
    var _log = mt_chat_log();
    array_push(_log, { n: _name, m: _text });
    while (array_length(_log) > 5) { array_delete(_log, 0, 1); }
    mt_ui_toast(mt_ui_fit(_name, 12) + ": " + _text);
}

// The panel's text input answered.
function mt_chat_entered(_text) {
    _text = string_copy(string_trim(string(_text)), 1, 80);
    if (_text == "" || !__mt_rt().online) { return; }
    mt_send(MT_TO_ALL, { t: "ch", m: _text });
    mt_chat_add("You", _text);
}

function mt_chat_receive(_peer, _d) {
    if (!is_string(_d[$ "m"])) { return; }
    var _rt = __mt_rt();
    // One line a second from one player at most.
    if (_rt.frame - (_peer[$ "chat_frame"] ?? -1000) < 60) { return; }
    _peer.chat_frame = _rt.frame;
    var _text = string_copy(string_trim(_d.m), 1, 80);
    if (_text == "") { return; }
    mt_chat_add(string(_peer.name), _text);
}
