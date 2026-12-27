// Mistria Together - MtScreen.gml: the Multiplayer screens (DESIGN.md section 10).
// SPDX-License-Identifier: GPL-3.0-or-later
//
// Title screen: one Multiplayer window with a Join and a Host tab over one
// scrolling list. Join lists Steam friends who have a farm open, farms on the
// local network and saved servers; Host lists the player's own farms, each with
// Host settings (password, money) before Play.
// While playing: the multiplayer key opens a small panel (players, invite,
// chat, pause, Farm settings, Leave / Stop hosting). Personal preferences and
// the bug report are in the game's own Settings screen, in a Multiplayer section.
//
// Every button is registered by its label (mt_ui_page_add), so the test rig
// can press the same buttons a player does (dev commands ui_page / ui_tap /
// ui_type in MtDev.gml).

#macro MT_SCREEN_WIDTH 230
#macro MT_WINDOW_WIDTH 300
#macro MT_WINDOW_HEIGHT 194
#macro MT_INVITE_ROWS 6

// --- the page registry ------------------------------------------------------------

function mt_ui_page_begin(_id) {
    var _rt = __mt_rt();
    _rt.ui_page = { id: _id, items: [] };
    _rt.ui_page_seq = (_rt[$ "ui_page_seq"] ?? 0) + 1;     // tells the rig a rebuild
}

function mt_ui_page_add(_label, _node) {
    var _p = __mt_rt()[$ "ui_page"];
    if (_p != undefined) { array_push(_p.items, { label: string(_label), node: _node }); }
}

// A text input that the rig can answer (ui_type).
function mt_text_input(_title, _prefill, _max, _callback, _args = []) {
    // The game limits a text by its width in pixels, not by its letters: room for
    // `_max` letters, as far as the screen allows, and never less than for a name.
    var _wide = clamp(_max * 7, 143, 230);
    var _p = text_input_popup(mt_menu_text(_title), _prefill, _wide, _callback, _args);
    if (_wide + 24 > _p.backplate.get_width()) { _p.backplate.set_width(_wide + 24); }
    __mt_rt().ui_input = _p;
    mt_ui_page_begin("input:" + _title);
    return _p;
}

// Buttons that only lead away are beige, so that the pink ones stand out.
function mt_button_quiet(_b) {
    _b.set_sprites_from_key("spr_ui_main_menu_button");
    _b.text_label.enabled_lut = CommonLutIndex.BlackOnBeige;
    return _b;
}

function mt_label_is_quiet(_label) {
    return _label == "Back" || _label == "Close" || _label == "Cancel";
}

// A text popup with buttons. `_buttons` is an array of [label, callback, args].
// The first button is also what Escape does.
function mt_popup(_id, _title, _text, _buttons) {
    var _p = mt_menu_text_popup(mt_menu_text(_title), mt_menu_text(_text));
    mt_ui_page_begin(_id);
    var _nodes = [];
    for (var _i = 0; _i < array_length(_buttons); _i++) {
        var _b = _buttons[_i];
        var _node = _p.create_button(mt_menu_text(_b[0]), array_length(_b) > 1 ? _b[1] : undefined, array_length(_b) > 2 ? _b[2] : [], undefined, undefined, false);
        if (mt_label_is_quiet(_b[0])) { mt_button_quiet(_node); }
        mt_ui_page_add(_b[0], _node);
        array_push(_nodes, _node);
    }
    // The game spaces two short buttons only: lay them out by their widths,
    // side by side, and widen the popup when they need it.
    var _gap = 12;
    var _total = -_gap;
    for (var _k = 0; _k < array_length(_nodes); _k++) { _total += _nodes[_k].get_width() + _gap; }
    if (_total + 24 > _p.backplate.get_width()) { _p.backplate.set_width(_total + 24); }
    var _x = -floor(_total / 2);
    for (var _m = 0; _m < array_length(_nodes); _m++) {
        var _w = _nodes[_m].get_width();
        _nodes[_m].set_x(_x + floor(_w / 2));
        _x += _w + _gap;
    }
    _p.spawn();
    return _p;
}

// --- building a screen ----------------------------------------------------------------

function mt_screen(_id, _title, _width = MT_SCREEN_WIDTH) {
    var _p = ANCHOR.spawn_menu(Menu.Popup);
    _p.backplate.set_width(_width);
    _p.add_title(mt_menu_text(_title));
    _p.title.set_think_callback(mt_menu_list_think, [_p]);
    _p.spawn();
    mt_ui_page_begin(_id);
    return { popup: _p, y: _p.header.get_y() + _p.header.get_height() + 7, width: _width, id: _id };
}

// One full-width button, or `_cols` buttons side by side when called with
// _col 0.._cols-1 (the last one ends the row).
function mt_screen_button(_s, _label, _callback, _args = [], _col = 0, _cols = 1, _max_chars = 0) {
    var _gap = 6;
    var _inner = _s.width - 24;
    var _w = floor((_inner - _gap * (_cols - 1)) / _cols);
    var _x = -floor(_inner / 2) + _col * (_w + _gap) + floor(_w / 2);
    var _limit = _max_chars > 0 ? _max_chars : floor(_w / 6);
    var _b = _s.popup.create_button(mt_menu_text(mt_ui_fit(_label, _limit)), _callback, _args, undefined, undefined, false)
        .set_align(Align.Center, Align.TopIn)
        .set_y(_s.y)
        .set_x(_x)
        .set_width(_w)
        .remove_glyph();
    if (mt_label_is_quiet(_label)) { mt_button_quiet(_b); }
    mt_ui_page_add(_label, _b);
    if (_col == _cols - 1) {
        _s.popup.pilot.request_newline();
        _s.y += _b.get_height() + 5;
    }
    return _b;
}

// A line of text; `_heading` draws a section heading in the header colour.
function mt_screen_label(_s, _text, _heading = false) {
    ANCHOR.text(_s.popup.backplate)
        .set_align(Align.Center, Align.TopIn)
        .set_y(_s.y)
        .set_lut(COMMON_LUT, _heading ? CommonLutIndex.Header : CommonLutIndex.Standard)
        .set_text_align(TextAlign.Center)
        .set_key(mt_menu_text(mt_ui_fit(_text, floor(_s.width / 5))));
    _s.y += 15;
    array_push(__mt_rt().ui_page.items, { label: "text:" + string(_text), node: undefined });
}

function mt_screen_done(_s) {
    _s.popup.backplate.set_height(_s.y + 8);
    ANCHOR.set_active_pilot(_s.popup.pilot);
}

// --- the title window ------------------------------------------------------------------

// A window of a fixed size with its title on the upper edge, a scrolling list
// inside and its buttons below (mt_window_button).
function mt_window(_id, _title) {
    var _p = ANCHOR.spawn_menu(Menu.Popup);
    _p.backplate.set_width(MT_WINDOW_WIDTH);
    _p.add_title(mt_menu_text(_title));
    _p.header.set_width(130).set_y(-10);
    _p.backplate.set_height(MT_WINDOW_HEIGHT + 32).set_y(floor((MT_WINDOW_HEIGHT + 32) / 2) - 115);
    _p.mt_placed = true;
    _p.title.set_think_callback(mt_menu_list_think, [_p]);
    _p.spawn();
    mt_ui_page_begin(_id);
    return { popup: _p, y: 14, width: MT_WINDOW_WIDTH, id: _id, list: undefined };
}

// The list fills the window below what is already in it.
function mt_window_list(_s) {
    _s.list = create_scroller(_s.popup.backplate, Vec2(10, _s.y), Vec2(MT_WINDOW_WIDTH - 36, MT_WINDOW_HEIGHT - _s.y - 10));
    _s.list.subscribe_to_pilot(_s.popup.pilot);
    _s.list.outline.enable();
    return _s.list;
}

function mt_window_button(_s, _label, _callback, _args, _col, _cols) {
    var _b = mt_screen_button(_s, _label, _callback, _args, _col, _cols);
    _b.set_y(MT_WINDOW_HEIGHT - 1);
    return _b;
}

function mt_window_heading(_s, _icon, _text) {
    var _head = _s.list.new_header(_icon, mt_menu_text(_text));
    // The game puts the text right after the icon: a narrower icon is centred in
    // the width of the widest, so that all headings start at the same place.
    var _room = max(0, sprite_get_width(spr_ui_generic_relationship_icon) - sprite_get_width(_icon));
    var _left = floor(_room / 2);
    _head.icon_node.add_x(_left);
    _head.icon_node.children[0].add_x(_room - _left);
    array_push(__mt_rt().ui_page.items, { label: "text:" + _text, node: undefined });
}

function mt_window_note(_s, _text) {
    ANCHOR.text(_s.list.new_element(24))
        .set_align(Align.Center, Align.Middle)
        .set_lut(COMMON_LUT, CommonLutIndex.DarkPurple)
        .set_text(_text);
    array_push(__mt_rt().ui_page.items, { label: "text:" + _text, node: undefined });
}

// A row that can be chosen; it closes the window like a popup's buttons do.
function mt_window_choice(_s, _height, _label, _callback, _args) {
    var _row = _s.list.new_element(_height)
        .add_to_pilot(_s.popup.pilot, true)
        .set_tap_callback(function(_popup, _call, _with) {
            _popup.close();
            function_execute_alt(_call, _with);
        }, [_s.popup, _callback, _args]);
    mt_ui_page_add(_label, _row);
    return _row;
}

// One line: a name, a grey detail after it, a word on the right, and a lock.
// Returns the row; `mt_right` is the text on the right.
function mt_window_row(_s, _label, _name, _detail, _right, _locked, _callback, _args) {
    var _row = mt_window_choice(_s, 26, _label, _callback, _args);
    var _n = ANCHOR.text(_row)
        .set_align(Align.LeftIn, Align.Middle)
        .set_x(12)
        .set_lut(COMMON_LUT)
        .set_text(mt_ui_fit(_name, 18));
    if (_detail != "") {
        ANCHOR.text(_n)
            .set_align(Align.RightOut, Align.Middle)
            .set_x(8)
            .set_lut(COMMON_LUT, CommonLutIndex.Blue)
            .set_text(mt_ui_fit(_detail, 20));
    }
    _row.mt_right = ANCHOR.text(_row)
        .set_align(Align.RightIn, Align.Middle)
        .set_x(_locked ? -28 : -10)
        .set_lut(COMMON_LUT)
        .set_text(_right);
    if (_locked) {
        ANCHOR.sprite(_row)
            .set_align(Align.RightIn, Align.Middle)
            .set_x(-8)
            .set_sprite(spr_ui_generic_lock_icon);
    }
    return _row;
}

// Close whatever screen of ours is on top (before opening the next one).
function mt_screen_close_top() {
    try {
        var _top = ANCHOR.get_menu(Menu.Popup);
        if (_top != undefined && !_top.close_requested) { _top.close(); }
    } catch (_e) {}
}

// --- the Multiplayer screen (title) -------------------------------------------------

// `_tab`: "join" or "host". `_scroll`: how far down the list starts.
function mt_mp_open(_tab = "join", _scroll = 0) {
    var _rt = __mt_rt();
    if (_rt.dir == undefined) { mt_ipc_init(); }
    var _s = mt_window("mp_" + _tab, "Multiplayer");
    _rt.mp = { tab: _tab, list: undefined };
    // The open tab is pink, the other one beige; the rig sees the brackets.
    var _join = mt_screen_button(_s, _tab == "join" ? "[ Join ]" : "Join", mt_mp_open, ["join"], 0, 2);
    var _host = mt_screen_button(_s, _tab == "host" ? "[ Host ]" : "Host", mt_mp_open, ["host"], 1, 2);
    _join.text_label.set_text("Join");
    _host.text_label.set_text("Host");
    mt_button_quiet(_tab == "join" ? _host : _join);
    _rt.mp.list = mt_window_list(_s);
    if (_tab == "host") { mt_mp_host_tab(_s); } else { mt_mp_join_tab(_s); }
    if (_scroll > 0) { _s.list.scroll_by_amount(_scroll); }
    ANCHOR.set_active_pilot(_s.popup.pilot);
    // Open farms come and go: refresh the Join tab while it is open.
    if (_tab == "join") {
        _s.popup.header.set_think_callback(mt_mp_watch, [_s.popup, mt_mp_lan_key()]);
    }
    return _s;
}

function mt_mp_lan() {
    var _link = mt_menu_link();
    return mt_dev_lan((_link != undefined && is_array(_link[$ "lan"])) ? _link.lan : []);
}

// What the rows are and do. The player counts are left out: they only change a
// row's text, which is updated in place.
function mt_mp_lan_key() {
    var _lan = mt_mp_lan();
    var _key = "";
    for (var _i = 0; _i < array_length(_lan); _i++) {
        var _g = _lan[_i];
        _key += string(_g[$ "addr"]) + "|" + string(_g[$ "locked"]) + "|" + mt_mp_lan_farm(_g) + ";";
    }
    _key += string(mt_steam().on);
    var _open = mt_steam_hosts();
    for (var _j = 0; _j < array_length(_open); _j++) {
        _key += string(_open[_j].addr) + mt_steam_label(_open[_j]) + ";";
    }
    return _key;
}

function mt_mp_lan_farm(_g) {
    if (is_string(_g[$ "farm"]) && _g.farm != "") { return _g.farm; }
    var _n = string(_g[$ "name"] ?? "");
    return _n != "" ? _n : "Private farm";
}

function mt_mp_lan_label(_g) {
    return mt_ui_fit(mt_mp_lan_farm(_g), 14) + "  " + mt_mp_lan_count(_g) + (_g[$ "locked"] == true ? "  (locked)" : "");
}

// Bring the player counts of the shown rows up to date.
function mt_mp_relabel(_popup) {
    var _rows = _popup[$ "mt_rows"];
    if (_rows == undefined) { return; }
    var _lan = mt_mp_lan();
    var _items = __mt_rt().ui_page.items;
    for (var _i = 0; _i < min(array_length(_rows), array_length(_lan)); _i++) {
        var _row = _rows[_i];
        var _label = mt_mp_lan_label(_lan[_i]);
        if (_label == _row.label) { continue; }
        _row.label = _label;
        _row.node.mt_right.set_text(mt_mp_lan_count(_lan[_i]));
        for (var _j = 0; _j < array_length(_items); _j++) {
            if (_items[_j].node == _row.node) { _items[_j].label = _label; }
        }
    }
}

function mt_mp_lan_count(_g) { return string(_g[$ "players"] ?? "?") + "/8"; }

// Every half second: bring the Join tab up to date with the nearby list.
function mt_mp_watch(_popup, _key) {
    var _rt = __mt_rt();
    _popup.mt_watch = (_popup[$ "mt_watch"] ?? 0) + 1;
    if (_popup.mt_watch % 30 != 0) { return; }
    if (_popup.close_requested || ANCHOR.get_menu(Menu.Popup) != _popup || !_popup.canvas.is_unlocked()) { return; }
    if (mt_mp_lan_key() == _key) {
        try { mt_mp_relabel(_popup); }
        catch (_e) { mmapi_warn_rate_limited("mt_mp_relabel", MT_MOD, "could not update the nearby list: " + string(_e)); }
        return;
    }
    var _list = _rt.mp.list;
    var _scroll = _list != undefined ? _list.get_current_y() - 1 : 0;
    _popup.close();
    mt_mp_open("join", _scroll);
}

function mt_mp_join_tab(_s) {
    if (mt_menu_link() == undefined) {
        mt_window_note(_s, "The helper program is not running.");
        mt_window_note(_s, "Run its installer once, then try again.");
        mt_window_button(_s, "Back", undefined, [], 0, 1);
        return;
    }
    mt_window_heading(_s, spr_ui_generic_relationship_icon, "Friends");
    var _open = mt_steam_hosts();
    if (!mt_steam().on) {
        mt_window_note(_s, "Steam is not connected.");
    } else if (array_length(_open) == 0) {
        mt_window_note(_s, "Searching for friends' farms...");
    }
    for (var _o = 0; _o < array_length(_open); _o++) {
        var _host = _open[_o];
        var _shut = _host[$ "locked"] == true;
        mt_window_row(_s, mt_steam_label(_host), string(_host.name), string(_host[$ "farm"] ?? ""), "", _shut, mt_mp_choose, [string(_host.addr), _shut, string(_host.name)]);
    }
    mt_window_heading(_s, spr_ui_generic_my_farm_icon, "Local");
    var _lan = mt_mp_lan();
    if (array_length(_lan) == 0) { mt_window_note(_s, "Searching for local farms..."); }
    _s.popup.mt_rows = [];
    for (var _i = 0; _i < array_length(_lan); _i++) {
        var _g = _lan[_i];
        var _label = mt_mp_lan_label(_g);
        var _node = mt_window_row(_s, _label, mt_mp_lan_farm(_g), "", mt_mp_lan_count(_g), _g[$ "locked"] == true, mt_mp_choose, [string(_g[$ "addr"]), _g[$ "locked"] == true, mt_mp_lan_farm(_g)]);
        array_push(_s.popup.mt_rows, { node: _node, label: _label });
    }
    // Saved addresses: only there for who uses them.
    var _servers = mt_config().friends;
    if (array_length(_servers) > 0) { mt_window_heading(_s, spr_ui_journal_magic_pin_icon, "Servers"); }
    for (var _f = 0; _f < array_length(_servers); _f++) {
        mt_window_row(_s, string(_servers[_f].name), string(_servers[_f].name), string(_servers[_f].address), "", false, mt_mp_friend, [_f]);
    }
    mt_window_button(_s, "Back", undefined, [], 0, 2);
    mt_window_button(_s, "Add server", mt_mp_add_friend, [], 1, 2);
}

function mt_mp_friend(_index) {
    var _friends = mt_config().friends;
    if (_index < 0 || _index >= array_length(_friends)) { return; }
    var _f = _friends[_index];
    var _s = mt_screen("friend", string(_f.name));
    mt_screen_label(_s, string(_f.address));
    mt_screen_button(_s, "Join", mt_mp_choose, [string(_f.address), false, string(_f.name)]);
    mt_screen_button(_s, "Remove", mt_mp_friend_remove, [_index]);
    mt_screen_button(_s, "Back", mt_mp_open, ["join"]);
    mt_screen_done(_s);
}

function mt_mp_friend_remove(_index) {
    mt_mp_forget_friend(_index);
    mt_mp_open("join");
}

// Remove a saved friend, and the password remembered for its address unless
// another friend uses the same one.
function mt_mp_forget_friend(_index) {
    var _friends = mt_config().friends;
    if (_index < 0 || _index >= array_length(_friends)) { return; }
    var _addr = _friends[_index].address;
    array_delete(_friends, _index, 1);
    for (var _i = 0; _i < array_length(_friends); _i++) {
        if (_friends[_i].address == _addr) { _addr = ""; break; }
    }
    if (_addr != "") { struct_remove(mt_config().join_passwords, string(_addr)); }
    mt_menu_save_config();
}

// Add server: the address first. It can be joined once, or saved with a name.
function mt_mp_add_friend(_unused = 0) {
    mt_text_input("Server address", "", 253, mt_mp_address_entered);
}

function mt_mp_address_entered(_addr) {
    _addr = string_trim(string(_addr));
    if (_addr == "" || string_length(_addr) > 253) { return; }
    mt_popup("add_friend", "Add server", _addr, [
        ["Back", mt_mp_open, ["join"]],
        ["Join now", mt_mp_choose, [_addr, false, _addr]],
        ["Save", mt_mp_save_friend_named, [_addr]],
    ]);
}

function mt_mp_save_friend_named(_addr) {
    __mt_rt().pending_friend_addr = _addr;
    mt_text_input("Server name", "", 32, mt_mp_friend_named);
}

function mt_mp_friend_named(_name) {
    var _addr = __mt_rt()[$ "pending_friend_addr"] ?? "";
    _name = string_trim(string(_name));
    if (_addr == "" || _name == "") { return; }
    var _friends = mt_config().friends;
    for (var _i = 0; _i < array_length(_friends); _i++) {
        if (string_lower(_friends[_i].name) == string_lower(_name)) {
            mt_popup("friend_exists", "Servers", "A server with that name is already saved.", [["OK", mt_mp_open, ["join"]]]);
            return;
        }
    }
    array_push(_friends, { name: _name, address: _addr });
    mt_menu_save_config();
    mt_mp_open("join");
}

// A farm was chosen: a locked farm without a known password asks for it
// first; then the title-screen join flow (MtFarm.gml) takes over.
function mt_mp_choose(_addr, _locked, _label) {
    _addr = string_trim(string(_addr));
    if (_addr == "") { return; }
    if (mt_in_world()) {
        mt_popup("join_from_title", "Multiplayer", "Joining a farm starts from the title screen. Your own saves are never used for joining.", [["OK"]]);
        return;
    }
    if (_locked && mt_join_password(_addr) == "") {
        __mt_rt().pending_join = { addr: _addr, label: _label };
        mt_text_input("Password for " + mt_ui_fit(_label, 20), "", 64, mt_mp_password_entered);
        return;
    }
    mt_farm_begin_join(_addr);
}

function mt_mp_password_entered(_password) {
    var _j = __mt_rt()[$ "pending_join"];
    if (_j == undefined) { return; }
    mt_join_password_set(_j.addr, string(_password));
    mt_farm_begin_join(_j.addr);
}

// The password remembered for an address ("" = none), per friend or farm.
function mt_join_password(_addr) {
    var _pw = mt_config().join_passwords[$ string(_addr)];
    return is_string(_pw) ? _pw : "";
}

function mt_join_password_set(_addr, _password) {
    var _all = mt_config().join_passwords;
    if (_password == "") { struct_remove(_all, string(_addr)); } else { _all[$ string(_addr)] = _password; }
    mt_menu_save_config();
}

// --- the Host tab and Host settings --------------------------------------------------

// The player's own farms (never farmhand saves), newest first.
function mt_mp_own_farms() {
    var _out = [];
    try {
        var _data = Setup.load_menu_data;
        for (var _i = 0; _i < _data.count(); _i++) {
            var _h = _data.get(_i);
            var _bundle = _h[$ "load_bundle"];
            if (_bundle == undefined) { continue; }
            var _tag = mt_farm_read_tag(_bundle.game_ident);
            if (is_struct(_tag) && _tag[$ "role"] == "farmhand") { continue; }
            array_push(_out, _h);
        }
    } catch (_e) {
        mmapi_warn_rate_limited("mt_mp_farms", MT_MOD, "could not list the farms: " + string(_e));
    }
    return _out;
}

function mt_mp_host_tab(_s) {
    var _farms = mt_mp_own_farms();
    if (array_length(_farms) == 0) { mt_window_note(_s, "No farms yet."); }
    for (var _i = 0; _i < array_length(_farms); _i++) {
        try { mt_mp_farm_card(_s, _farms[_i], _i); }
        catch (_e) { mmapi_warn_rate_limited("mt_mp_card", MT_MOD, "could not draw a farm: " + string(_e)); }
    }
    mt_window_button(_s, "Back", undefined, [], 0, 2);
    mt_window_button(_s, "New", mt_mp_new_farm, [], 1, 2);
}

// One farm, drawn like a save in the game's own Load menu.
function mt_mp_farm_card(_s, _h, _index) {
    var _season = get_seasons(_h.calendar_time);
    var _card = mt_window_choice(_s, 60, string(_h.farm_name) + " - " + string(_h.name), mt_host_settings_open, [_index]);
    var _pic = spr_ui_load_save_sprite_bg_spring;
    if (_season == Season.Summer) { _pic = spr_ui_load_save_sprite_bg_summer; }
    if (_season == Season.Fall) { _pic = spr_ui_load_save_sprite_bg_fall; }
    if (_season == Season.Winter) { _pic = spr_ui_load_save_sprite_bg_winter; }
    var _box = ANCHOR.sprite(_card)
        .set_x(12)
        .set_align(Align.LeftIn, Align.Middle)
        .set_sprite(_pic);
    ANCHOR.create_ari_node(_box, _h.preset, 25, 36, 1, _s.list.canvas);
    ANCHOR.text(_box)
        .set_align(Align.RightOut, Align.TopIn)
        .set_xy(12, 2)
        .set_lut(COMMON_LUT, CommonLutIndex.Blue)
        .set_text(mt_ui_fit(string(_h.farm_name), 26));
    ANCHOR.text(_box)
        .set_align(Align.RightOut, Align.TopIn)
        .set_xy(12, 17)
        .set_lut(COMMON_LUT)
        .set_text(mt_ui_fit(string(_h.name), 26));
    var _name = season_to_string(_season);
    ANCHOR.text(_box)
        .set_align(Align.RightOut, Align.TopIn)
        .set_xy(12, 32)
        .set_lut(COMMON_LUT)
        .set_text(string_upper(string_copy(_name, 1, 1)) + string_delete(_name, 1, 1) + " " + string(get_days(_h.calendar_time) + 1) + ", year " + string(get_years(_h.calendar_time) + 1));
}

// A new farm starts with the game's own opening; it is hosted by itself after it.
function mt_mp_new_farm(_unused = 0) {
    mt_popup("new_farm", "New farm", "Start a new farm? Your friends can join as soon as the opening is over.", [
        ["Back", mt_mp_open, ["host"]],
        ["Start", mt_mp_new_game],
    ]);
}

function mt_mp_new_game(_unused = 0) {
    var _b = __mt_rt()[$ "new_game_button"];
    if (_b == undefined || _b.freed) { return; }
    __mt_rt().host_new = 0;
    ANCHOR.tap_node(_b);
}

// A farm started from the Host tab opens for friends once the opening is over: the
// player woke up at home (day_zero), or nothing has played for ten seconds.
function mt_host_tick_new() {
    var _rt = __mt_rt();
    if (_rt[$ "host_new"] == undefined) { return; }
    if (_rt.menu_mode != "off" || mt_farm_is_farmhand()) { _rt.host_new = undefined; return; }
    var _home = CURRENT_LOCATION_ID == LocationId.Farm || CURRENT_LOCATION_ID == LocationId.PlayerHome;
    if (!_home || MIST.is_running() || TAXI.is_traveling() || ANCHOR.get_menu(Menu.Customization) != undefined) {
        _rt.host_new = 0;
        return;
    }
    _rt.host_new += 1;
    if (_rt.host_new < (MIST.scene_history.contains("day_zero") ? 60 : 600)) { return; }
    _rt.host_new = undefined;
    mt_host_begin(mt_host_setup_current());
}

// Host settings are stored with the farm (its host tag) and prefilled next
// time. `_rt.host_setup` holds them while the screen is open.
function mt_host_setup_for(_ident, _farm_name, _host_name, _path = undefined) {
    var _tag = mt_farm_read_tag(_ident);
    mt_farm_use_file(_tag, _path);
    var _t = (is_struct(_tag) && _tag[$ "role"] == "host") ? _tag : {};
    return {
        ident: _ident,
        farm_name: string(_farm_name),
        host_name: string(_host_name),
        password: is_string(_t[$ "password"]) ? _t.password : "",
        // A farm hosted for the first time shares its gold; later its own choice counts.
        wallet: (_t[$ "wallet_next"] ?? _t[$ "wallet"] ?? "shared") == "shared" ? "shared" : "separate",
        mines: _t[$ "mines_own"] != true,
        rank: _t[$ "rank"] == "separate" ? "separate" : "shared",
        tag: _tag,
    };
}

function mt_host_settings_open(_index) {
    var _farms = mt_mp_own_farms();
    if (_index < 0 || _index >= array_length(_farms)) { return; }
    var _h = _farms[_index];
    var _rt = __mt_rt();
    _rt.host_setup = mt_host_setup_for(_h.load_bundle.game_ident, _h.farm_name, _h.name, _h.load_bundle.loader.save_path);
    _rt.host_setup.index = _index;
    mt_host_settings();
}

// The loaded farm's password as the running game has it (the file is only as
// new as the last save), else `_saved`.
function mt_host_password_here(_saved) {
    var _f = mt_farm_state();
    if (is_struct(_f.tag) && _f.tag[$ "role"] == "host" && is_string(_f.tag[$ "password"])) { return _f.tag.password; }
    var _kept = _f[$ "host_password"];
    return (is_string(_kept) && _kept != "") ? _kept : _saved;
}

// Has the loaded farm been hosted before (so that its wallet is a choice)?
function mt_host_was_hosted() {
    var _t = mt_farm_state().tag;
    return is_struct(_t) && _t[$ "role"] == "host";
}

// Inside a solo game: host the farm that is loaded (from the F9 panel).
function mt_host_settings_here(_unused = 0) {
    var _rt = __mt_rt();
    _rt.host_setup = mt_host_setup_for(Game.unique_identifier, ARI.farm_name, ARI.name);
    _rt.host_setup.index = -1;
    // The running game is the record: its wallet and mines, not the file's.
    if (mt_host_was_hosted()) { _rt.host_setup.wallet = mt_money_state().mode; }
    _rt.host_setup.mines = mt_farm_state()[$ "mines_pref"] != false;
    _rt.host_setup.rank = mt_farm_state()[$ "rank_separate"] == true ? "separate" : "shared";
    _rt.host_setup.password = mt_host_password_here(_rt.host_setup.password);
    mt_host_settings();
}

function mt_host_settings() {
    var _hs = __mt_rt().host_setup;
    var _cfg = mt_config();
    var _s = mt_screen("host_settings", "Host " + mt_ui_fit(_hs.farm_name, 18));
    mt_screen_button(_s, "Password: " + (_hs.password == "" ? "None" : "Set"), mt_host_set_password);
    mt_screen_button(_s, "Money: " + _hs.wallet, mt_host_toggle, ["wallet"]);
    // Only for a farm that chose separate ranks in an older version.
    if (_hs.rank == "separate") { mt_screen_button(_s, "Town rank: separate", mt_host_toggle, ["rank"]); }
    // Set in the settings file; shown here so that it can be switched off.
    if (_cfg.relay != "") { mt_screen_button(_s, "Relay: " + _cfg.relay, mt_host_set_relay, [], 0, 1, 34); }
    mt_screen_button(_s, "Back", _hs.index >= 0 ? mt_mp_open : undefined, _hs.index >= 0 ? ["host"] : [], 0, 2);
    mt_screen_button(_s, _hs.index >= 0 ? "Play" : "Start hosting", mt_host_play, [], 1, 2);
    mt_screen_done(_s);
}

function mt_host_toggle(_what) {
    var _hs = __mt_rt().host_setup;
    if (_what == "wallet") { _hs.wallet = _hs.wallet == "shared" ? "separate" : "shared"; }
    if (_what == "rank") { _hs.rank = _hs.rank == "shared" ? "separate" : "shared"; }
    mt_host_settings();
}

function mt_host_set_password(_unused = 0) {
    var _hs = __mt_rt().host_setup;
    if (_hs.password != "") {
        mt_popup("host_password", "Password", "This farm has a password.", [
            ["Back", mt_host_settings],
            ["Change", mt_host_ask_password],
            ["Remove", mt_host_password_entered, [""]],
        ]);
        return;
    }
    mt_host_ask_password();
}

function mt_host_ask_password(_unused = 0) {
    // Not prefilled: the current password is not shown in clear text.
    mt_text_input("Password for this farm", "", 64, mt_host_password_entered);
}

function mt_host_password_entered(_password) {
    __mt_rt().host_setup.password = string(_password);
    mt_host_settings();
}

function mt_host_set_relay(_unused = 0) {
    if (mt_config().relay != "") {
        mt_popup("host_relay", "Relay", "Hosting through " + mt_config().relay + ".", [
            ["Back", mt_host_settings],
            ["Change", mt_host_ask_relay],
            ["Host here", mt_host_relay_entered, [""]],
        ]);
        return;
    }
    mt_host_ask_relay();
}

function mt_host_ask_relay(_unused = 0) {
    mt_text_input("Relay server address", mt_config().relay, 253, mt_host_relay_entered);
}

function mt_host_relay_entered(_addr) {
    mt_config().relay = string_trim(string(_addr));
    mt_menu_save_config();
    mt_host_settings();
}

// Play (title) or Start hosting (in a solo game).
function mt_host_play(_unused = 0) {
    var _rt = __mt_rt();
    var _hs = _rt.host_setup;
    if (_hs.index < 0) {
        mt_host_begin(_hs);
        return;
    }
    // Store the settings with the farm, then load it; hosting starts when it is in.
    mt_host_write_tag(_hs);
    _rt.session_password = _hs.password;
    mt_menu_set("host");
    try {
        var _farms = mt_mp_own_farms();
        var _bundle = _farms[_hs.index].load_bundle;
        var _state = LoadState.Load(_bundle);
        patch_save(_state.loader);
        mt_farm_close_title();
        Setup.enter_game(_state);
    } catch (_e) {
        mt_warn("could not load the farm to host: " + string(_e));
        mt_menu_set("off");     // or the companion would host whatever loads next
        mt_popup("host_failed", "Multiplayer", "Could not load that farm.", [["OK"]]);
    }
}

// The farm's settings into its host tag (sidecar) before it is loaded. The
// wallet is a request (`wallet_next`): switching moves gold, which happens in
// the game once the farm is loaded (mt_host_apply_next).
function mt_host_write_tag(_hs) {
    var _t = is_struct(_hs.tag) && _hs.tag[$ "role"] == "host" ? _hs.tag
        : { v: 1, role: "host", farm_id: string(_hs.ident), farm_name: _hs.farm_name, host_name: _hs.host_name, wallet: "separate" };
    _t.password = _hs.password;
    _t.mines = _hs.mines;
    _t.rank = _hs.rank;
    if (_hs.wallet != (_t[$ "wallet"] ?? "separate")) { _t.wallet_next = _hs.wallet; }
    else if (_t[$ "wallet_next"] != undefined) { struct_remove(_t, "wallet_next"); }
    try {
        var _path = mmapi_modsave_file(MT_MOD, string(_hs.ident));
        // The folder only exists after the first save of a tagged farm.
        // (filename_dir does not exist in this runtime.)
        var _dir = mmapi_mod_data_dir(MT_MOD) + "/saves";
        if (!directory_exists(_dir)) { directory_create(_dir); }
        save_text_file(_path, json_stringify(_t));
        if (!file_exists(_path)) { mt_warn("could not store the host settings at " + _path); }
    } catch (_e) {
        mt_warn("could not store the host settings: " + string(_e));
    }
}

// Host settings applied to the running game, then hosting starts. The
// shortcut session_host (MtDev.gml) uses this too.
function mt_host_begin(_hs) {
    var _rt = __mt_rt();
    if (mt_farm_is_farmhand()) {
        mt_popup("farmhand_host", "Multiplayer", "A farmhand cannot host. Host one of your own farms from the title screen.", [["OK"]]);
        return;
    }
    _rt.session_password = _hs.password;
    if (mt_in_world()) {
        if (_hs.wallet != mt_money_state().mode) { mt_money_switch(_hs.wallet, mt_host_was_hosted()); }
        mt_farm_state().mines_pref = _hs.mines;
        mt_farm_state().rank_separate = _hs.rank == "separate";
        var _f = mt_farm_state();
        if (is_struct(_f.tag) && _f.tag[$ "role"] == "host") { _f.tag.password = _hs.password; }
        else { _f.host_password = _hs.password; }
    }
    mt_menu_set("host");
}

// A host farm was loaded with a wallet change requested from Host settings.
function mt_host_apply_next() {
    var _f = mt_farm_state();
    var _t = _f.tag;
    if (!is_struct(_t) || _t[$ "role"] != "host") { return; }
    if (is_string(_t[$ "password"])) { __mt_rt().session_password = _t.password; }
    var _next = _t[$ "wallet_next"];
    if (_next == undefined) { return; }
    struct_remove(_t, "wallet_next");
    if (_next != mt_money_state().mode) { mt_money_switch(_next); }
}

// The current settings of the loaded farm (for the session_host shortcut).
function mt_host_setup_current() {
    var _hs = mt_host_setup_for(Game.unique_identifier, ARI.farm_name, ARI.name);
    _hs.index = -1;
    if (mt_host_was_hosted()) { _hs.wallet = mt_money_state().mode; }
    _hs.mines = mt_farm_state()[$ "mines_pref"] != false;
    _hs.rank = mt_farm_state()[$ "rank_separate"] == true ? "separate" : "shared";
    _hs.password = mt_host_password_here(_hs.password);
    return _hs;
}

// --- the panel (multiplayer key while playing) ----------------------------------------

function mt_chat_open() {
    mt_text_input("Say something", "", 80, mt_chat_entered);
}

function mt_panel_open(_unused = 0) {
    var _rt = __mt_rt();
    var _link = mt_menu_link();
    var _s = mt_screen("panel", "Multiplayer");
    if (_link == undefined) {
        mt_screen_label(_s, "The helper program is not running.");
        mt_screen_button(_s, "Close", undefined);
        mt_screen_done(_s);
        return;
    }
    var _mode = is_string(_link[$ "mode"]) ? _link.mode : "off";
    if (_mode == "off" && _rt.menu_mode != "off") { _mode = _rt.menu_mode; }
    if (_rt.online) {
        mt_screen_label(_s, (mt_is_host() ? "Hosting: " : "Playing on " + mt_peer_name(_rt.host_id) + "'s farm: ") + string(array_length(_rt.peer_ids) + 1) + "/8");
        // Four lines fit: with more players the last one counts the rest.
        var _others = array_length(_rt.peer_ids);
        var _named = _others > 4 ? 3 : _others;
        for (var _i = 0; _i < _named; _i++) {
            var _peer = _rt.peers[$ string(_rt.peer_ids[_i])];
            if (_peer == undefined) { continue; }
            mt_screen_label(_s, mt_ui_fit(_peer.name, 14) + (_peer.id == _rt.host_id ? " (host)" : "") + (_peer.ping >= 0 ? "  " + string(round(_peer.ping)) + " ms" : ""));
        }
        if (_others > _named) { mt_screen_label(_s, "and " + string(_others - _named) + " more"); }
        // The last chat lines, and a button to say something.
        var _chat = mt_chat_log();
        for (var _c = max(0, array_length(_chat) - 3); _c < array_length(_chat); _c++) {
            mt_screen_label(_s, mt_ui_fit(_chat[_c].n, 10) + ": " + _chat[_c].m);
        }
        if (mt_couple_line() != undefined) { mt_screen_button(_s, mt_couple_line(), mt_couple_open); }
        if (mt_is_host()) {
            // Through a relay the farm is not on this computer.
            if (mt_steam().on && mt_config().relay == "") {
                mt_screen_button(_s, "Invite friends", mt_steam_invite_open);
            }
            mt_screen_button(_s, "Say something", mt_chat_open);
            mt_screen_button(_s, mt_world_state().st_paused ? "Resume game" : "Pause game", mt_menu_toggle_pause, [], 0, 2);
            mt_screen_button(_s, "Farm settings", mt_farm_settings_open, [], 1, 2);
        } else {
            mt_screen_button(_s, "Say something", mt_chat_open);
        }
    } else if (_mode == "off") {
        if (mt_farm_is_farmhand()) {
            mt_screen_label(_s, "Not connected to the host.");
        } else {
            mt_screen_label(_s, "Playing alone.");
            mt_screen_button(_s, "Host this farm", mt_host_settings_here);
        }
    } else {
        var _detail = is_string(_link[$ "detail"]) ? _link.detail : "";
        mt_screen_label(_s, _mode == "host" ? "Starting to host..." : "Connecting to " + mt_ui_fit(mt_addr_name(_link[$ "addr"]), 18) + "...");
        if (_detail != "" && _link[$ "state"] == "error") {
            // The whole text does not fit in a line of the panel.
            var _far = string_pos("cannot reach", _detail) > 0 || string_pos("no answer", _detail) > 0;
            mt_screen_label(_s, _far ? "No answer yet, still trying." : _detail);
        }
    }
    if (_mode != "off" || _rt.online) {
        mt_screen_button(_s, mt_is_host() || _mode == "host" ? "Stop hosting" : "Leave", mt_menu_on_disconnect, [], 0, 2);
        mt_screen_button(_s, "Close", undefined, [], 1, 2);
    } else {
        mt_screen_button(_s, "Close", undefined);
    }
    mt_screen_done(_s);
}

// The host's settings for the farm while it is open.
function mt_farm_settings_open(_unused = 0) {
    var _link = mt_menu_link();
    var _s = mt_screen("farm_settings", "Farm settings");
    var _wm = mt_money_state();
    var _target = (_wm.pending != "" ? _wm.pending : _wm.mode) == "shared" ? "separate" : "shared";
    mt_screen_button(_s, "Money: " + _wm.mode + (_wm.pending != "" ? " (" + _wm.pending + " tomorrow)" : ""), mt_menu_wallet_confirm, [_target], 0, 1, 36);
    if (mt_farm_state()[$ "rank_separate"] == true) {
        mt_screen_button(_s, "Town rank: separate", mt_menu_toggle_rank, [false], 0, 1, 36);
    }
    var _hosts = _link != undefined ? _link[$ "hosts"] : undefined;
    if (is_array(_hosts) && array_length(_hosts) > 0) {
        mt_screen_label(_s, "Your address, for Add server", true);
        for (var _i = 0; _i < min(3, array_length(_hosts)); _i++) { mt_screen_label(_s, string(_hosts[_i])); }
    }
    mt_screen_button(_s, "Back", mt_panel_open);
    mt_screen_done(_s);
}

// --- Steam ---------------------------------------------------------------------------

// What the helper program knows about Steam (`steam` in link.json):
// { on, friends: [{ addr, name, playing, farm, locked }], join, join_n }.
function mt_steam() {
    var _link = mt_menu_link();
    var _s = mt_dev_steam((_link != undefined && is_struct(_link[$ "steam"])) ? _link.steam : undefined);
    if (_s == undefined || _s[$ "on"] != true || !is_array(_s[$ "friends"])) {
        return { on: false, friends: [], join: "", join_n: 0 };
    }
    return _s;
}

// The friends whose farm is open.
function mt_steam_hosts() {
    var _all = mt_steam().friends;
    var _out = [];
    for (var _i = 0; _i < array_length(_all); _i++) {
        if (is_string(_all[_i][$ "farm"])) { array_push(_out, _all[_i]); }
    }
    return _out;
}

function mt_steam_label(_friend) {
    var _farm = string(_friend[$ "farm"] ?? "");
    return mt_ui_fit(string(_friend.name), 14) + (_farm != "" ? " - " + mt_ui_fit(_farm, 14) : "") + (_friend[$ "locked"] == true ? "  (locked)" : "");
}

// How an address is called on the screen: a Steam number says nothing.
function mt_addr_name(_addr) {
    _addr = string(_addr);
    if (string_pos("steam:", _addr) != 1) { return _addr; }
    var _all = mt_steam().friends;
    for (var _i = 0; _i < array_length(_all); _i++) {
        if (_all[_i][$ "addr"] == _addr) { return string(_all[_i].name); }
    }
    return "your friend";
}

function mt_steam_invite_open(_page = 0) {
    var _s = mt_screen("steam_invite", "Invite friends");
    var _all = mt_steam().friends;
    var _n = array_length(_all);
    if (_n == 0) { mt_screen_label(_s, "No Steam friend is online."); }
    var _rows = MT_INVITE_ROWS;
    var _pages = max(1, ceil(_n / _rows));
    _page = clamp(_page, 0, _pages - 1);
    for (var _i = _page * _rows; _i < min(_n, (_page + 1) * _rows); _i++) {
        var _f = _all[_i];
        mt_screen_button(_s, mt_ui_fit(string(_f.name), 22) + (_f[$ "playing"] == true ? "  (in the game)" : ""), mt_steam_invite, [string(_f.addr), string(_f.name)], 0, 1, 40);
    }
    if (_pages > 1) {
        mt_screen_button(_s, "Previous", mt_steam_invite_open, [(_page + _pages - 1) % _pages], 0, 2);
        mt_screen_button(_s, "Next", mt_steam_invite_open, [(_page + 1) % _pages], 1, 2);
    }
    mt_screen_button(_s, "Back", mt_panel_open);
    mt_screen_done(_s);
}

function mt_steam_invite(_addr, _name) {
    var _rt = __mt_rt();
    _rt.control_seq += 1;
    mt_ipc_write_control(json_stringify({
        seq: _rt.control_seq, nonce: irandom(999999999), mode: "invite", addr: _addr,
    }));
    mt_ui_toast("Invited " + mt_ui_fit(_name, 20));
}

// The tick does not run at the title: look there once a second as long as it is
// shown. `_turn` ends an older loop when the title opens again.
function mt_steam_title_loop(_turn) {
    var _rt = __mt_rt();
    if (_rt[$ "steam_loop"] != _turn || mt_in_world()) { return; }
    // A sign of life: the companion closes Steam, and with it the friends list and
    // every way to join, 15 s after the last one.
    _rt.game_wake = (_rt[$ "game_wake"] ?? 0) + 1;
    try { mt_ipc_write_game(true); }
    catch (_ew) { mmapi_warn_rate_limited("mt_title_beat", MT_MOD, "could not show that the game runs: " + string(_ew)); }
    try { mt_steam_check_join(); }
    catch (_e) { mmapi_warn_rate_limited("mt_steam_join", MT_MOD, "could not look for a Steam join: " + string(_e)); }
    new_chain()
        .join(LinkId.Timer, 60)
        .append(LinkId.Function, mt_steam_title_loop, [_turn]);
}

// The player chose "Join Game" or took an invitation in Steam.
function mt_steam_check_join() {
    var _rt = __mt_rt();
    var _st = mt_steam();
    if (!is_numeric(_st[$ "join_n"]) || _st.join_n <= 0) { return; }
    var _link = mt_menu_link();
    var _key = (_link != undefined ? string(_link.epoch) : "") + ":" + string(_st.join_n);
    if (_rt[$ "steam_join_seen"] == _key) { return; }
    // At the title a click is needed first: not before the menu is there.
    if (!mt_in_world() && ANCHOR.get_menu(Menu.Title) == undefined) { return; }
    _rt.steam_join_seen = _key;
    var _addr = string(_st.join);
    var _locked = false;
    for (var _i = 0; _i < array_length(_st.friends); _i++) {
        if (_st.friends[_i][$ "addr"] == _addr) { _locked = _st.friends[_i][$ "locked"] == true; }
    }
    mt_mp_choose(_addr, _locked, mt_addr_name(_addr));
}

// --- the game's Settings screen ------------------------------------------------------

// ui.menu_opened: add a Multiplayer section to the game's Settings screen
// (its categories are plain list entries; adding one after it opened works).
function mt_settings_on_menu_opened(_ctx) {
    try {
        var _settings = ANCHOR.get_menu(Menu.Settings);
        if (_settings == undefined || _settings[$ "mt_added"] == true || _settings[$ "categories"] == undefined) { return; }
        _settings.mt_added = true;
        var _el = _settings.create_category("mt_multiplayer", method(_settings, mt_settings_fill), spr_ui_journal_settings_icon_gameplay);
        _el.text_label.set_text("Multiplayer");
        _settings.categories.mt_multiplayer = _el;
        mt_log("Multiplayer section added to the game's Settings");
    } catch (_e) {
        mmapi_warn_rate_limited("mt_settings", MT_MOD, "could not add Multiplayer to Settings: " + string(_e));
    }
}

// One Settings row: a caption and a button under it, as the game draws them.
function mt_settings_row(_menu, _caption, _label, _callback) {
    var _tab = _menu.option_scroller.new_element(42);
    ANCHOR.text(_tab)
        .set_xy(7, 2)
        .set_align(Align.LeftIn, Align.TopIn)
        .set_key(mt_menu_text(_caption))
        .set_lut(COMMON_LUT);
    var _button = ANCHOR.nine_slice(_tab)
        .set_align(Align.LeftIn, Align.BottomIn)
        .set_xy(7, -5)
        .set_size(84, COMMON_BUTTON_HEIGHT)
        .set_sprites_from_key("spr_ui_button")
        .add_to_pilot(_menu.option_pilot, true)
        .add_hover_outline()
        .add_text_label(mt_menu_text(_label), COMMON_LUT, CommonLutIndex.Dark);
    if (_callback != undefined) { _button.set_tap_callback(_callback, [_button]); }
    mt_ui_page_add(_caption, _button);
    return _button;
}

// Runs as the Settings menu (self) when the Multiplayer section is opened.
function mt_settings_fill() {
    var _cfg = mt_config();
    mt_ui_page_begin("settings_multiplayer");
    mt_settings_row(self, "Show player names", _cfg.name_tags ? "On" : "Off", function(_node) {
        var _c = mt_config();
        _c.name_tags = !_c.name_tags;
        mt_menu_save_config();
        _node.text_label.set_text(_c.name_tags ? "On" : "Off");
    });
    mt_settings_row(self, "Multiplayer key", string(_cfg.menu_key), function(_node) {
        var _c = mt_config();
        _c.menu_key = mt_ui_next_menu_key(_c.menu_key);
        mt_ui_bind_menu_key(_c.menu_key);
        mt_menu_save_config();
        _node.text_label.set_text(mt_menu_text(_c.menu_key));
    });
    // The helper program is only asked while playing.
    if (mt_in_world()) { mt_settings_row(self, "Logs for a bug report", "Copy", function(_node) { mt_menu_copy_logs(); }); }
}

// What a host can do about the companion's error `_d`.
function mt_host_error_advice(_d) {
    if (string_pos("cannot host", _d) > 0) { return "If another program uses that port, close it; then host again from the multiplayer key."; }
    if (string_pos("wrong password", _d) > 0) { return "Choose Stop hosting, then Host this farm to change the password."; }
    if (string_pos(" - retrying", _d) > 0) { return "It keeps trying by itself. Choose Stop hosting to give up."; }
    return "Choose Stop hosting, then host again from the multiplayer key.";
}

// Per frame while playing: a host whose hosting failed (port in use, relay
// unreachable) gets a popup that says what happened, once per problem.
function mt_screen_tick_errors() {
    var _rt = __mt_rt();
    // Hosting worked or was stopped: the next failure is news again.
    if (_rt.link_state == "hosting" || _rt.link_state == "idle") { _rt.host_error_shown = ""; }
    if (_rt.online || _rt.link_state != "error" || _rt[$ "menu_mode"] != "host") { return; }
    var _d = string(_rt.link_detail);
    if (_d == "" || _d == (_rt[$ "host_error_shown"] ?? "")) { return; }
    if (ANCHOR.get_menu(Menu.Popup) != undefined) { return; }
    _rt.host_error_shown = _d;
    mt_popup("host_error", "Cannot host", _d + ". " + mt_host_error_advice(_d), [["OK"]]);
}
