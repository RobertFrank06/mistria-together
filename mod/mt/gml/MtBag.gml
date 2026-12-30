// Mistria Together - MtBag.gml: what a farmhand carries, kept in the host's save.
// SPDX-License-Identifier: GPL-3.0-or-later
//
// As the gold (MtMoney.gml, DESIGN.md section 6): the farm and what was taken from
// it must be from the same day, or items are lost or doubled. The farmhand sends its
// bag whenever it changes (`bg`); it lies in the host's ledger, which is written with
// every save of the farm. A farmhand that joins gets the bag of the world it joins:
// after a crash of its own game what it had, after the host went back to its morning
// what it had then. Only a dropped connection to the same world leaves it alone.

function mt_bag_state() {
    var _rt = __mt_rt();
    // Removed at the title: a world loaded again is another one.
    if (_rt[$ "bag"] == undefined) {
        _rt.bag = {
            mine: string(irandom(I32_MAX)),     // host: names this loaded world
            world: undefined,                   // guest: the host's world the bag belongs to
            ok: false,                          // guest: the bag is the one of that world
            wait: undefined,                    // guest: a bag from the host, not in place yet
            sent: "",
        };
    }
    return _rt.bag;
}

function mt_bag_reset() {
    var _b = mt_bag_state();
    // It never got into place: the next hello has to bring it again.
    if (_b.wait != undefined) { _b.world = undefined; }
    _b.ok = false;
    _b.wait = undefined;
    _b.sent = "";
}

function mt_bag_pack() {
    return {
        inv: ARI.inventory.serialize(),
        armor: ARI.armor.serialize(),
        lost: LOST_AND_FOUND.serialize(),
        renown: RENOWN_REWARD_INVENTORY.serialize(),
        mail: ARI.inbox.serialize(),
    };
}

// Changes with everything put in or taken out (`updates`), without building the text.
function mt_bag_mark() {
    var _mark = "";
    var _all = [ARI.inventory, ARI.armor, LOST_AND_FOUND, RENOWN_REWARD_INVENTORY];
    for (var _i = 0; _i < array_length(_all); _i++) {
        var _n = _all[_i].size();
        var _sum = 0;
        for (var _j = 0; _j < _n; _j++) {
            var _slot = _all[_i].slot(_j);
            _sum += _slot.updates * 1000 + _slot.count;
        }
        _mark += string(_n) + ":" + string(_sum) + ";";
    }
    var _mail = ARI.inbox.contents;
    var _taken = 0;
    for (var _k = 0; _k < _mail.count(); _k++) {
        var _l = _mail.get(_k);
        _taken += (_l.items_taken ? 1 : 0) + (_l.read ? 1000 : 0);
    }
    return _mark + string(_mail.count()) + ":" + string(_taken);
}

// Host, for a farmhand that just said hello: this world, and what it carries in it.
function mt_bag_tell(_to, _e) {
    mt_send(_to, { t: "bg", w: mt_bag_state().mine, b: _e == undefined ? undefined : _e[$ "bag"],
        o: _e != undefined && is_struct(_e[$ "owed"]) ? _e.owed.day : undefined });
}

function mt_bag_on_message(_peer, _d) {
    var _b = mt_bag_state();
    if (mt_is_host()) {
        var _m = mt_money_state();
        var _fh = _m.peer_fhid[$ string(_peer.id)];
        if (_fh == undefined || !is_struct(_d[$ "b"]) || !is_array(_d.b[$ "inv"])) { return; }
        if (_m.ledger[$ _fh] == undefined) { _m.ledger[$ _fh] = { name: string(_peer.name) }; }
        _m.ledger[$ _fh].bag = _d.b;
        // Its morning comes with mail and what was found in the night, after the farm
        // was saved: add that to the save. Not if the farm's own morning is still to come.
        if (_d[$ "m"] == CALENDAR.time) { mt_bag_into_save(_fh, _d.b); }
        return;
    }
    if (_peer.id != __mt_rt().host_id) { return; }
    var _same = _b.world != undefined && _b.world == _d[$ "w"];
    if (_b.world != undefined && !_same) { mt_money_other_world(_d[$ "o"]); }
    _b.world = _d[$ "w"];
    _b.sent = "";
    _b.wait = !_same && is_struct(_d[$ "b"]) ? _d.b : undefined;
    _b.ok = _b.wait == undefined;
}

// Host: the farm's newest save gets this farmhand's bag.
function mt_bag_into_save(_fh, _bag) {
    var _tag = mt_farm_read_tag(mt_farm_id());
    if (!is_struct(_tag) || _tag[$ "role"] != "host") { return; }
    var _name = filename_name(exact_save_path(Game.unique_identifier, false));
    var _file = is_struct(_tag[$ "files"]) ? _tag.files[$ _name] : undefined;
    if (!is_struct(_file) || !is_struct(_file[$ "farmhands"]) || !is_struct(_file.farmhands[$ _fh])) { return; }
    _file.farmhands[$ _fh].bag = _bag;
    if (is_struct(_tag[$ "farmhands"]) && is_struct(_tag.farmhands[$ _fh])) { _tag.farmhands[$ _fh].bag = _bag; }
    save_text_file(mmapi_modsave_file(MT_MOD, string(mt_farm_id())), json_stringify(_tag));
}

// Guest: send the bag. `_morning`: it is being saved with the new day.
function mt_bag_send(_morning = false) {
    var _b = mt_bag_state();
    if (!mt_is_guest() || !_b.ok || ARI == undefined) { return; }
    _b.sent = mt_bag_mark();
    mt_send(MT_TO_HOST, { t: "bg", b: mt_bag_pack(), m: _morning ? CALENDAR.time : undefined });
}

function mt_bag_put(_inventory, _data) {
    if (!is_array(_data)) { return; }
    _inventory.deserialize(_data);
    for (var _i = 0; _i < _inventory.size(); _i++) { _inventory.slot(_i).updates += 1; }
}

function mt_bag_apply(_bag) {
    mt_bag_put(ARI.inventory, _bag[$ "inv"]);
    mt_bag_put(ARI.armor, _bag[$ "armor"]);
    mt_bag_put(LOST_AND_FOUND, _bag[$ "lost"]);
    mt_bag_put(RENOWN_REWARD_INVENTORY, _bag[$ "renown"]);
    if (is_array(_bag[$ "mail"])) {
        ARI.inbox.contents.clear();
        ARI.inbox.deserialize(_bag.mail);
    }
    mt_log("the bag is the one of this farm's day");
}

// Per frame, guest in the world.
function mt_bag_tick() {
    if (!mt_is_guest()) { return; }
    var _b = mt_bag_state();
    // With a chest open an item can be on the cursor, in no bag. Otherwise the others are
    // told what the chest holds as it changes, and the bag must go with it.
    var _chest = ANCHOR.get_menu(Menu.Storage);
    if (_chest != undefined) {
        var _hand = _chest[$ "left_menu"] == undefined ? undefined : _chest.left_menu[$ "hand_node"];
        if (_hand == undefined || _hand.get_enabled() || _b.wait != undefined || !_b.ok || !mt_sync_state().adopted) { return; }
        if (__mt_rt().frame % 15 == 0 && mt_bag_mark() != _b.sent) { mt_bag_send(); }
        return;
    }
    if (mt_items_state().held != "") { return; }
    if (_b.wait != undefined) {
        // Not under a menu that shows it. A popup does not.
        for (var _i = 0; _i < ANCHOR.open_menus.count(); _i++) {
            var _menu = ANCHOR.open_menus.get(_i);
            if (_menu.type != Menu.Popup && _menu.data.pause != PauseStatus.EMPTY) { return; }
        }
        var _bag = _b.wait;
        _b.wait = undefined;
        _b.ok = true;
        mt_bag_apply(_bag);
    }
    if (!_b.ok || !mt_sync_state().adopted || __mt_rt().frame % 15 != 0) { return; }
    if (mt_bag_mark() != _b.sent) { mt_bag_send(); }
}
