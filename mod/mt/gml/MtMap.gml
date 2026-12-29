// Mistria Together - MtMap.gml: the other players on the game's map.
// SPDX-License-Identifier: GPL-3.0-or-later
//
// The map (MapMenu.gml) has points ("hubs") on each of its pages and puts whoever is
// nearest to one beside it. The others get the same: their head over the point's own
// row, with the name on it. Where they are comes with their pose, twice a second from
// anywhere, so they move while the map is open.

// The page of the map a place belongs to: itself, or what it is entered from.
function mt_map_page(_location) {
    for (var _i = 0; _i < 4; _i++) {
        var _hubs = MAP_HUBS[_location];
        if (_hubs != undefined && array_length(_hubs) > 0) { return _location; }
        _location = LOCATIONS[_location].map_location;
    }
    return _location;
}

// Of a pose that came (`mt_players_on_pose`): the last spot out of doors is kept, for the
// places that have no point on the map (the mines, coops and barns, secret rooms).
function mt_map_note(_peer) {
    var _at = mt_map_position(_peer);
    if (_at != undefined && MAP_HUBS[_at.location_id] != undefined && array_length(MAP_HUBS[_at.location_id]) > 0) { _peer.outside = _at; }
}

// Where a player is, as the map understands it. Undefined: not known (yet).
function mt_map_position(_peer) {
    var _n = array_length(_peer.buf);
    if (_n == 0 || !is_string(_peer.loc)) { return undefined; }
    var _at = _peer.buf[_n - 1];
    var _colon = string_pos(":", _peer.loc);
    var _first = _colon == 0 ? _peer.loc : string_copy(_peer.loc, 1, _colon - 1);
    if (_first == "dng") { return new LocationPosition(LocationId.Dungeon, Vec2(_at.x, _at.y)); }
    if (_first == "" || string_digits(_first) != _first || real(_first) >= LocationId.LEN) { return undefined; }
    return new LocationPosition(real(_first), Vec2(_at.x, _at.y));
}

// The number of the point nearest to a position on the open page, or -1.
function mt_map_nearest(_menu, _hubs, _pos, _queue) {
    var _hub = _menu.find_hub_for(_hubs, _pos, _queue, _menu.selected_location_id);
    for (var _i = 0; _i < array_length(_hubs); _i++) { if (_hubs[_i] == _hub) { return _i; } }
    return -1;
}

// The number of the point on the open page that a player belongs to, or -1.
function mt_map_hub(_menu, _hubs, _peer, _queue) {
    var _page = _menu.selected_location_id;
    var _pos = mt_map_position(_peer);
    if (_pos == undefined || mt_map_page(_pos.location_id) != _page) { return -1; }
    var _i = mt_map_nearest(_menu, _hubs, _pos, _queue);
    if (_i >= 0) { return _i; }
    var _out = _peer[$ "outside"];
    if (_out == undefined || _out.location_id != _page) {
        // The way into the mines, by which everything under the Narrows is entered.
        if (_page != LocationId.Narrows) { return -1; }
        _out = new LocationPosition(_page, Vec2(776, 416));
    }
    return mt_map_nearest(_menu, _hubs, _out, _queue);
}

// Per frame.
function mt_map_tick() {
    var _menu = ANCHOR.get_menu(Menu.Map);
    if (_menu == undefined || _menu.selected_location_id == undefined) { return; }
    var _rt = __mt_rt();
    var _hubs = MAP_HUBS[_menu.selected_location_id];
    if (array_length(_hubs) == 0) { return; }
    var _fresh = _menu[$ "mt_page"] != _hubs[0].node;     // the game just drew this page
    if (!_fresh && _rt.frame % 30 != 0) { return; }

    var _here = [];
    var _mark = "";
    var _queue = ds_priority_create();
    for (var _i = 0; _i < array_length(_rt.peer_ids); _i++) {
        var _peer = mt_peer(_rt.peer_ids[_i]);
        var _hub = _peer == undefined ? -1 : mt_map_hub(_menu, _hubs, _peer, _queue);
        if (_hub < 0) { continue; }
        array_push(_here, { hub: _hub, name: string(_peer.name) });
        _mark += string(_peer.id) + ":" + string(_hub) + ";";
    }
    ds_priority_destroy(_queue);
    if (!_fresh && _mark == _menu.mt_mark) { return; }

    // The page's own things went with the page.
    if (!_fresh) { for (var _k = 0; _k < array_length(_menu.mt_heads); _k++) { ANCHOR.free_node(_menu.mt_heads[_k]); } }
    _menu.mt_page = _hubs[0].node;
    _menu.mt_mark = _mark;
    _menu.mt_heads = [];
    _menu.mt_here = _here;
    var _rows = {};
    for (var _j = 0; _j < array_length(_here); _j++) {
        var _node = _hubs[_here[_j].hub].node;
        var _key = string(_here[_j].hub);
        if (_rows[$ _key] == undefined) {
            // The game's heads stand in a square around the point, 11 pixels each.
            var _top = 0;
            for (var _c = 0; _c < array_length(_node.children); _c++) { _top = min(_top, _node.children[_c].get_y()); }
            _rows[$ _key] = _top;
        }
        _rows[$ _key] -= 12;
        var _head = ANCHOR.sprite(_node)
            .set_sprite(spr_ui_generic_icon_npc_small_player)
            .set_xy(-5, _rows[$ _key])
            .set_speed(1);
        ANCHOR.text(_head)
            .set_text(mt_ui_fit(_here[_j].name, 14))
            .set_lut(COMMON_LUT, CommonLutIndex.WhitePureBlack)
            .set_xy(13, 0);
        array_push(_menu.mt_heads, _head);
    }
}
