// Mistria Together - MtScreen.gml: the Multiplayer screens (DESIGN.md section 10).
// SPDX-License-Identifier: GPL-3.0-or-later
//
// Title screen: one Multiplayer window with a Join and a Host tab over one
// scrolling list, as in Terraria. Join lists Steam friends who have a farm open,
// farms on the local network and saved servers; Host lists the player's own farms,
// each with its settings (who can join, password, money) before Play.
// While playing: Multiplayer in the journal opens a small panel (players, invite,
// chat, pause, settings, Leave / Stop hosting).
// Escape presses the Back, Close or Cancel button of every page.
//
// Every button is registered by its label (mt_ui_page_add), so the test rig
// can press the same buttons a player does (dev commands ui_page / ui_tap /
// ui_type in MtDev.gml).

#macro MT_SCREEN_WIDTH 230
#macro MT_WINDOW_WIDTH 300
#macro MT_WINDOW_HEIGHT 194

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

// A text input that the rig can answer (ui_type). Cancel and Escape close it and
// call `_back`.
function mt_text_input(_title, _prefill, _max, _callback, _args = [], _back = undefined, _back_args = []) {
    // The game limits a text by its width in pixels, not by its letters: room for
    // `_max` letters, as far as the screen allows, and never less than for a name.
    var _wide = clamp(_max * 7, 143, 230);
    var _p = text_input_popup(mt_menu_text(_title), _prefill, _wide, _callback, _args);
    if (_wide + 24 > _p.backplate.get_width()) { _p.backplate.set_width(_wide + 24); }
    __mt_rt().ui_input = _p;
    mt_ui_page_begin("input:" + _title);
    _p.mt_cancel = [_back, _back_args];
    if (_p.buttons.count() > 0) {
        var _ok = _p.buttons.first();
        var _no = _p.create_button(mt_menu_text("Cancel"), mt_text_input_cancel, [_p], undefined, undefined, false, false).remove_glyph();
        mt_button_quiet(_no);
        _no.set_x(-floor((_no.get_width() + 12) / 2));
        _ok.set_x(floor((_ok.get_width() + 12) / 2));
        mt_ui_page_add("Cancel", _no);
        mt_ui_page_add("Confirm", _ok);
    }
    _p.title.set_think_callback(mt_text_input_think, [_p]);
    return _p;
}

// The keyboard itself, not the game's Back input: that can be bound to a letter.
function mt_text_input_think(_p) {
    mt_menu_place(_p);
    if (_p.close_requested || !_p.canvas.is_unlocked()) { return; }
    if (keyboard_check_pressed(vk_escape) || mt_dev_escape()) { mt_text_input_cancel(_p); }
}

function mt_text_input_cancel(_p) {
    if (_p.close_requested) { return; }
    _p.name_input.set_text("");     // the game hands a text over however it closes
    _p.name_input.set_takes_input(false);   // or it swallows keys while it fades out
    __mt_rt().text_escaped = get_timer();
    _p.close();
    if (_p.mt_cancel[0] != undefined) { function_execute_alt(_p.mt_cancel[0], _p.mt_cancel[1]); }
}

// Buttons that only lead away are beige, so that the pink ones stand out.
function mt_button_quiet(_b) {
    _b.set_sprites_from_key("spr_ui_main_menu_button");
    _b.text_label.enabled_lut = CommonLutIndex.BlackOnBeige;
    return _b;
}

function mt_label_is_quiet(_label) {
    return _label == "Back" || _label == "Close" || _label == "Cancel" || _label == "Later";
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
    mt_menu_swap(_p);
    return _p;
}

// --- building a screen ----------------------------------------------------------------

function mt_screen(_id, _title, _width = MT_SCREEN_WIDTH) {
    var _p = ANCHOR.spawn_menu(Menu.Popup);
    _p.backplate.set_width(_width);
    _p.add_title(mt_menu_text(_title));
    _p.title.set_think_callback(mt_menu_place, [_p]);
    mt_menu_escape(_p);
    _p.spawn();
    mt_menu_swap(_p);
    mt_ui_page_begin(_id);
    return { popup: _p, y: _p.header.get_y() + _p.header.get_height() + 7, width: _width, id: _id };
}

// One full-width button, or `_cols` buttons side by side when called with
// _col 0.._cols-1 (the last one ends the row).
function mt_screen_button(_s, _label, _callback, _args = [], _col = 0, _cols = 1, _max_chars = 0) {
    if (_s[$ "after_label"] == true) { _s.y += 4; _s.after_label = false; }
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
    if (mt_label_is_quiet(_label)) { mt_button_quiet(_b); _s.popup.mt_back = _b; }
    mt_ui_page_add(_label, _b);
    if (_col == _cols - 1) {
        _s.popup.pilot.request_newline();
        _s.y += _b.get_height() + 5;
    }
    return _b;
}

// A line of text; `_heading` draws a section heading in the header colour.
function mt_screen_label(_s, _text, _heading = false) {
    var _t = ANCHOR.text(_s.popup.backplate)
        .set_align(Align.Center, Align.TopIn)
        .set_y(_s.y)
        .set_lut(COMMON_LUT, _heading ? CommonLutIndex.Header : CommonLutIndex.Standard)
        .set_text_align(TextAlign.Center)
        .set_key(mt_menu_text(string(_text)));
    // By its width: letters differ.
    for (var _n = string_length(_text) - 1; _n > 8 && _t.get_width() > _s.width - 20; _n--) {
        _t.set_key(mt_menu_text(mt_ui_fit(_text, _n)));
    }
    _s.after_label = true;
    _s.y += 15;
    mt_ui_page_add("text:" + string(_text), _t);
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
    // The title sticks out 10 above it. Centred, and lower on a small screen.
    var _room = ANCHOR.screen_canvas.height;
    var _high = min(MT_WINDOW_HEIGHT, _room - 50);
    var _top = floor((_room - _high - 32 + 10) / 2);
    _p.backplate.set_height(_high + 32).set_y(_top + floor((_high + 32) / 2) - floor(_room / 2));
    _p.mt_placed = true;
    _p.title.set_think_callback(mt_menu_place, [_p]);
    mt_menu_escape(_p);
    _p.spawn();
    mt_menu_swap(_p);
    mt_ui_page_begin(_id);
    return { popup: _p, y: 14, width: MT_WINDOW_WIDTH, high: _high, id: _id, list: undefined };
}

// The list fills the window below what is already in it.
function mt_window_list(_s) {
    _s.list = create_scroller(_s.popup.backplate, Vec2(10, _s.y), Vec2(MT_WINDOW_WIDTH - 36, _s.high - _s.y - 10));
    _s.list.subscribe_to_pilot(_s.popup.pilot);
    _s.list.outline.enable();
    return _s.list;
}

function mt_window_button(_s, _label, _callback, _args, _col, _cols) {
    var _b = mt_screen_button(_s, _label, _callback, _args, _col, _cols);
    _b.set_y(_s.high - 1);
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
// (`_stay`: it does not, and gets the row as its last argument.)
function mt_window_choice(_s, _height, _label, _callback, _args, _stay = false) {
    var _row = _s.list.new_element(_height).add_to_pilot(_s.popup.pilot, true);
    if (_stay) { array_push(_args, _row); }
    _row.set_tap_callback(function(_popup, _call, _with, _open) {
        if (!_open) { _popup.close(); }
        function_execute_alt(_call, _with);
    }, [_s.popup, _callback, _args, _stay]);
    mt_ui_page_add(_label, _row);
    return _row;
}

// One line: a name, a grey detail after it, a word on the right, and a lock.
// Returns the row; `mt_right` is the text on the right.
function mt_window_row(_s, _label, _name, _detail, _right, _locked, _callback, _args, _stay = false) {
    var _row = mt_window_choice(_s, 26, _label, _callback, _args, _stay);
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
    ANCHOR.sprite(_join).set_align(Align.LeftIn, Align.Middle).set_x(6).set_sprite(spr_ui_generic_relationship_icon);
    ANCHOR.sprite(_host).set_align(Align.LeftIn, Align.Middle).set_x(6).set_sprite(spr_ui_generic_my_farm_icon);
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

function mt_mp_players(_n) { return string(_n) + (_n == 1 ? " player" : " players"); }
function mt_mp_lan_count(_g) { return is_numeric(_g[$ "players"]) ? mt_mp_players(_g.players) : ""; }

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
    mt_text_input("Server address", "", 253, mt_mp_address_entered, [], mt_mp_open, ["join"]);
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
    mt_text_input("Server name", "", 32, mt_mp_friend_named, [], mt_mp_open, ["join"]);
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
        // An invitation taken while playing: joining starts from the title.
        mt_popup("leave_and_join", "Join " + mt_ui_fit(_label, 20) + "?", (mt_is_host() && array_length(__mt_rt().peer_ids) > 0 ? "This ends the session for your friends. " : "")
            + (mt_farm_is_farmhand() ? "You leave this farm." : "You leave your farm. What you did since you last slept is not saved."),
            [["Stay"], ["Leave and join", mt_mp_leave_and_join, [_addr, _locked, _label]]]);
        return;
    }
    if (_locked && mt_join_password(_addr) == "") {
        __mt_rt().pending_join = { addr: _addr, label: _label };
        mt_text_input("Password for " + mt_ui_fit(_label, 20), "", 64, mt_mp_password_entered, [], mt_mp_open, ["join"]);
        return;
    }
    mt_farm_begin_join(_addr);
}

// Back to the title, where mt_steam_title_loop goes on with the join.
function mt_mp_leave_and_join(_addr, _locked, _label) {
    __mt_rt().join_after = { addr: _addr, locked: _locked, label: _label };
    mt_money_report_now();
    if (mt_farm_is_farmhand()) { mt_farm_save_leaving(); }
    mt_farm_leave("");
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
        bedtime: _t[$ "bedtime"] == "most" ? "most" : "all",
        rank: _t[$ "rank"] == "separate" ? "separate" : "shared",
        access: _t[$ "access"] == "invite" ? "invite" : "friends",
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

// Who can join the loaded farm over Steam: "friends", or "invite" for only those
// the host invites.
function mt_host_access_here(_saved) {
    var _f = mt_farm_state();
    if (is_struct(_f.tag) && _f.tag[$ "role"] == "host") { return _f.tag[$ "access"] == "invite" ? "invite" : "friends"; }
    return _f[$ "host_access"] ?? _saved;
}

function mt_host_keep_access(_access) {
    var _f = mt_farm_state();
    __mt_rt().session_access = _access;
    if (is_struct(_f.tag) && _f.tag[$ "role"] == "host") { _f.tag.access = _access; } else { _f.host_access = _access; }
}

function mt_host_access_label(_access) {
    return "Who can join: " + (_access == "invite" ? "Invited only" : "Steam friends");
}

// Has the loaded farm been hosted before (so that its wallet is a choice)?
function mt_host_was_hosted() {
    var _t = mt_farm_state().tag;
    return is_struct(_t) && _t[$ "role"] == "host";
}

// Inside a solo game: host the farm that is loaded (from the panel).
function mt_host_settings_here(_unused = 0) {
    var _rt = __mt_rt();
    _rt.host_setup = mt_host_setup_for(Game.unique_identifier, ARI.farm_name, ARI.name);
    _rt.host_setup.index = -1;
    // The running game is the record: its wallet and mines, not the file's.
    if (mt_host_was_hosted()) { _rt.host_setup.wallet = mt_money_state().mode; }
    _rt.host_setup.mines = mt_farm_state()[$ "mines_pref"] != false;
    _rt.host_setup.bedtime = mt_farm_state()[$ "bed_most"] == true ? "most" : "all";
    _rt.host_setup.rank = mt_farm_state()[$ "rank_separate"] == true ? "separate" : "shared";
    _rt.host_setup.password = mt_host_password_here(_rt.host_setup.password);
    _rt.host_setup.access = mt_host_access_here(_rt.host_setup.access);
    mt_host_settings();
}

function mt_host_settings() {
    var _hs = __mt_rt().host_setup;
    var _cfg = mt_config();
    var _s = mt_screen("host_settings", "Host " + mt_ui_fit(_hs.farm_name, 18));
    if (_cfg.relay == "") { mt_screen_button(_s, mt_host_access_label(_hs.access), mt_host_toggle, ["access"]); }
    mt_screen_button(_s, "Password: " + (_hs.password == "" ? "None" : "Set"), mt_host_set_password);
    mt_screen_button(_s, "Money: " + _hs.wallet, mt_host_toggle, ["wallet"]);
    mt_screen_button(_s, "Day ends: " + (_hs.bedtime == "most" ? "most in bed" : "all in bed"), mt_host_toggle, ["bedtime"]);
    // Only for a farm that chose separate ranks in an older version.
    if (_hs.rank == "separate") { mt_screen_button(_s, "Town rank: separate", mt_host_toggle, ["rank"]); }
    // Set in the settings file; shown here so that it can be switched off.
    if (_cfg.relay != "") { mt_screen_button(_s, "Stop using " + _cfg.relay, mt_host_leave_relay, [], 0, 1, 34); }
    mt_screen_button(_s, "Back", _hs.index >= 0 ? mt_mp_open : mt_panel_open, _hs.index >= 0 ? ["host"] : [], 0, 2);
    mt_screen_button(_s, _hs.index >= 0 ? "Play" : "Start hosting", mt_host_play, [], 1, 2);
    mt_screen_done(_s);
}

function mt_host_toggle(_what) {
    var _hs = __mt_rt().host_setup;
    if (_what == "wallet") { _hs.wallet = _hs.wallet == "shared" ? "separate" : "shared"; }
    if (_what == "access") { _hs.access = _hs.access == "invite" ? "friends" : "invite"; }
    if (_what == "bedtime") { _hs.bedtime = _hs.bedtime == "most" ? "all" : "most"; }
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
    mt_text_input("Password for this farm", "", 64, mt_host_password_entered, [], mt_host_settings);
}

function mt_host_password_entered(_password) {
    __mt_rt().host_setup.password = string(_password);
    mt_host_settings();
}

// Host from this computer again.
function mt_host_leave_relay(_unused = 0) {
    mt_config().relay = "";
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
    _rt.session_access = _hs.access;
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
    _t.bedtime = _hs.bedtime;
    _t.rank = _hs.rank;
    _t.access = _hs.access;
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
        if (_hs.wallet != mt_money_state().mode) { mt_money_switch(_hs.wallet); }
        mt_farm_state().mines_pref = _hs.mines;
        mt_farm_state().bed_most = _hs.bedtime == "most";
        mt_farm_state().rank_separate = _hs.rank == "separate";
        var _f = mt_farm_state();
        if (is_struct(_f.tag) && _f.tag[$ "role"] == "host") { _f.tag.password = _hs.password; }
        else { _f.host_password = _hs.password; }
        mt_host_keep_access(_hs.access);
    }
    mt_menu_set("host");
}

// A host farm was loaded with a wallet change requested from Host settings.
function mt_host_apply_next() {
    var _f = mt_farm_state();
    var _t = _f.tag;
    if (!is_struct(_t) || _t[$ "role"] != "host") { return; }
    if (is_string(_t[$ "password"])) { __mt_rt().session_password = _t.password; }
    __mt_rt().session_access = _t[$ "access"] == "invite" ? "invite" : "friends";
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
    _hs.bedtime = mt_farm_state()[$ "bed_most"] == true ? "most" : "all";
    _hs.rank = mt_farm_state()[$ "rank_separate"] == true ? "separate" : "shared";
    _hs.password = mt_host_password_here(_hs.password);
    _hs.access = mt_host_access_here(_hs.access);
    return _hs;
}

// --- the panel (Multiplayer in the journal) ----------------------------------------

function mt_chat_open() {
    mt_text_input("Say something", "", 80, mt_chat_entered, [], mt_panel_open);
}

// The other players, for the panel.
function mt_panel_people() {
    var _rt = __mt_rt();
    var _out = [];
    for (var _i = 0; _i < array_length(_rt.peer_ids); _i++) {
        var _peer = _rt.peers[$ string(_rt.peer_ids[_i])];
        if (_peer != undefined) { array_push(_out, _peer); }
    }
    return mt_dev_people(_out);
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
        mt_screen_label(_s, (mt_is_host() ? "Hosting: " : "Playing on " + mt_peer_name(_rt.host_id) + "'s farm: ") + mt_mp_players(array_length(_rt.peer_ids) + 1));
        // As many lines as the screen has room for beside the buttons: the players
        // first (the last line counts the rest), then the newest chat.
        var _people = mt_panel_people();
        var _chat = mt_chat_log();
        var _couple = mt_couple_line();
        // Through a relay the farm is not on this computer.
        var _invite = mt_is_host() && mt_steam().on && mt_config().relay == "";
        var _manage = mt_is_host() && (array_length(_people) > 0 || array_length(mt_farm_banned()) > 0);
        var _rows = 2 + (_couple != undefined ? 1 : 0) + (_invite || _manage ? 1 : 0);
        var _lines = floor((ANCHOR.screen_canvas.height - 8 - _s.y - 12 - _rows * 27) / 15);
        var _said = min(array_length(_chat), 3, max(1, _lines - array_length(_people)));
        var _others = array_length(_people);
        var _named = _others <= _lines - _said ? _others : max(1, _lines - _said - 1);
        for (var _i = 0; _i < _named; _i++) {
            var _peer = _people[_i];
            mt_screen_label(_s, mt_ui_fit(_peer.name, 14) + (_peer.id == _rt.host_id ? " (host)" : "") + (_peer.ping >= 0 ? "  " + string(round(_peer.ping)) + " ms" : ""));
        }
        if (_others > _named) { mt_screen_label(_s, "and " + string(_others - _named) + " more"); }
        // The last chat lines, and a button to say something.
        for (var _c = array_length(_chat) - _said; _c < array_length(_chat); _c++) {
            mt_screen_label(_s, mt_ui_fit(_chat[_c].n, 10) + ": " + _chat[_c].m);
        }
        if (_couple != undefined) { mt_screen_button(_s, _couple, mt_couple_open); }
        var _cols = (_invite ? 1 : 0) + (_manage ? 1 : 0);
        if (_invite) { mt_screen_button(_s, "Invite friends", mt_steam_invite_open, [], 0, _cols); }
        if (_manage) { mt_screen_button(_s, "Players", mt_people_open, [], _cols - 1, _cols); }
        mt_screen_button(_s, "Say something", mt_chat_open, [], 0, 2);
        mt_screen_button(_s, "Settings", mt_farm_settings_open, [], 1, 2);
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

// The host's list of who is here (to kick or ban) and who is banned (to take it back).
function mt_people_open(_unused = 0) {
    if (!mt_is_host()) { mt_panel_open(); return; }
    var _s = mt_window("people", "Players");
    mt_window_list(_s);
    var _people = mt_panel_people();
    if (array_length(_people) == 0) { mt_window_note(_s, "Nobody else is here."); }
    for (var _i = 0; _i < array_length(_people); _i++) {
        var _p = _people[_i];
        var _who = { id: _p.id, name: string(_p.name), fh: _p[$ "fhkey"] ?? "", pid: _p[$ "pid"] ?? "" };
        mt_window_row(_s, _who.name, _who.name, "", "Remove", false, mt_people_remove, [_who]);
    }
    var _banned = mt_farm_banned();
    if (array_length(_banned) > 0) { mt_window_heading(_s, spr_ui_generic_lock_icon, "Banned"); }
    for (var _b = 0; _b < array_length(_banned); _b++) {
        var _name = string(_banned[_b][$ "name"]);
        mt_window_row(_s, "banned:" + _name, _name, "", "Let back in", false, mt_people_unban, [_b]);
    }
    mt_window_button(_s, "Back", mt_panel_open, [], 0, 1);
    ANCHOR.set_active_pilot(_s.popup.pilot);
}

function mt_people_remove(_who) {
    mt_popup("people_remove", "Remove " + mt_ui_fit(_who.name, 14), "Kick: they can join again. Ban: they cannot, until you let them back in.", [
        ["Cancel", mt_people_open], ["Kick", mt_people_out, [_who, false]], ["Ban", mt_people_out, [_who, true]],
    ]);
}

function mt_people_out(_who, _ban) {
    mt_farm_kick(_who, _ban);
    mt_panel_open();
}

function mt_people_unban(_index) {
    mt_farm_unban(_index);
    mt_people_open();
}

// Settings while playing together: the farm's (host), and the player's own.
function mt_farm_settings_open(_unused = 0) {
    var _link = mt_menu_link();
    var _s = mt_screen("farm_settings", "Settings");
    if (mt_is_host()) {
        if (mt_config().relay == "") { mt_screen_button(_s, mt_host_access_label(mt_host_access_here("friends")), mt_farm_access_switch, [], 0, 1, 36); }
        var _wm = mt_money_state();
        var _target = (_wm.pending != "" ? _wm.pending : _wm.mode) == "shared" ? "separate" : "shared";
        mt_screen_button(_s, "Money: " + _wm.mode + (_wm.pending != "" ? " (" + _wm.pending + " tomorrow)" : ""), mt_menu_wallet_confirm, [_target], 0, 1, 36);
        mt_screen_button(_s, "Day ends: " + (mt_farm_state()[$ "bed_most"] == true ? "most in bed" : "all in bed"), mt_farm_bedtime_switch, [], 0, 1, 36);
        if (mt_farm_state()[$ "rank_separate"] == true) {
            mt_screen_button(_s, "Town rank: separate", mt_menu_toggle_rank, [false], 0, 1, 36);
        }
    }
    mt_screen_button(_s, "Player names: " + (mt_config().name_tags ? "On" : "Off"), mt_farm_names_switch);
    var _hosts = (mt_is_host() && _link != undefined) ? _link[$ "hosts"] : undefined;
    if (is_array(_hosts) && array_length(_hosts) > 0) {
        mt_screen_label(_s, "Without Steam: friends add this server", true);
        for (var _i = 0; _i < min(3, array_length(_hosts)); _i++) { mt_screen_label(_s, string(_hosts[_i])); }
    }
    mt_screen_button(_s, "Back", mt_panel_open);
    mt_screen_done(_s);
}

function mt_farm_bedtime_switch(_unused = 0) {
    mt_farm_state().bed_most = mt_farm_state()[$ "bed_most"] != true;
    mt_night_host_check();
    mt_farm_settings_open();
}

function mt_farm_names_switch(_unused = 0) {
    var _c = mt_config();
    _c.name_tags = !_c.name_tags;
    mt_menu_save_config();
    mt_farm_settings_open();
}

// At once, for the open farm too. Who is here stays.
function mt_farm_access_switch(_unused = 0) {
    var _rt = __mt_rt();
    var _access = mt_host_access_here("friends") == "invite" ? "friends" : "invite";
    mt_host_keep_access(_access);
    if (_rt[$ "session_asked"] != undefined) { _rt.session_asked.access = _access; }
    mt_menu_ask({ nonce: irandom(999999999), mode: "access", access: _access });
    mt_farm_settings_open();
}

// --- Steam ---------------------------------------------------------------------------

// What the helper program knows about Steam (`steam` in link.json):
// { on, friends in the game: [{ addr, name, playing, farm, locked }], join, join_n }.
function mt_steam() {
    var _link = mt_menu_link();
    var _s = mt_dev_steam((_link != undefined && is_struct(_link[$ "steam"])) ? _link.steam : undefined);
    if (_s == undefined || _s[$ "on"] != true || !is_array(_s[$ "friends"])) {
        return { on: false, friends: [], join: "", join_n: 0 };
    }
    return _s;
}

// All Steam friends (link.json only has those in the game).
function mt_steam_everybody() {
    var _rt = __mt_rt();
    if (_rt[$ "dev_steam"] == undefined && _rt.dir != undefined) {
        try {
            var _all = try_read_json_file(_rt.dir + "/friends.json", undefined, false);
            if (is_array(_all)) { return _all; }
        } catch (_e) {}
    }
    return mt_steam().friends;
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

// All Steam friends: who is online first (the helper sorts them).
function mt_steam_invite_open(_unused = 0) {
    var _s = mt_window("steam_invite", "Invite friends");
    mt_window_list(_s);
    var _all = mt_steam_everybody();
    if (array_length(_all) == 0) { mt_window_note(_s, mt_steam().on ? "No Steam friends found." : "Steam is not connected."); }
    for (var _i = 0; _i < array_length(_all); _i++) {
        var _f = _all[_i];
        var _state = _f[$ "playing"] == true ? "In the game" : (_f[$ "online"] == false ? "Offline" : "Online");
        mt_window_row(_s, string(_f.name), string(_f.name), "", _state, false, mt_steam_invite, [string(_f.addr), string(_f.name)], true);
    }
    mt_window_button(_s, "Back", mt_panel_open, [], 0, 1);
    ANCHOR.set_active_pilot(_s.popup.pilot);
}

function mt_steam_invite(_addr, _name, _row) {
    mt_menu_ask({ nonce: irandom(999999999), mode: "invite", addr: _addr });
    _row.mt_right.set_text("Invited");
    mt_log("invited " + mt_ui_fit(_name, 20));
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
    var _beat = mt_menu_beat();
    if (_beat != "" && _rt[$ "beat_last"] != undefined && _beat != _rt.beat_last) { _rt.beat_at = get_timer(); }
    _rt.beat_last = _beat;
    try {
        var _go = _rt[$ "join_after"];
        if (_go != undefined && mt_title_ready() && ANCHOR.get_menu(Menu.Popup) == undefined) {
            _rt.join_after = undefined;
            mt_mp_choose(_go.addr, _go.locked, _go.label);
        }
    } catch (_ej) { _rt.join_after = undefined; mt_warn("could not go on with the join: " + string(_ej)); }
    try { mt_update_tell(); }
    catch (_eu) { mmapi_warn_rate_limited("mt_update", MT_MOD, "could not tell about an update: " + string(_eu)); }
    try { mt_steam_check_join(); }
    catch (_e) { mmapi_warn_rate_limited("mt_steam_join", MT_MOD, "could not look for a Steam join: " + string(_e)); }
    new_chain()
        .join(LinkId.Timer, 60)
        .append(LinkId.Function, mt_steam_title_loop, [_turn]);
}

// A newer version has been downloaded (`update` in link.json): it can only go in
// while the game is closed. Said once, when nothing else is open.
function mt_update_tell() {
    var _rt = __mt_rt();
    var _link = mt_menu_link();
    var _v = _rt[$ "dev_update"] ?? (_link != undefined ? _link[$ "update"] : undefined);
    if (!is_string(_v) || _v == "") {
        // One that cannot go in by itself: some mods are switched off, or it failed three times.
        var _h = _rt[$ "dev_update_by_hand"] ?? (_link != undefined ? _link[$ "update_by_hand"] : undefined);
        if (!is_string(_h) || _h == "" || _rt[$ "update_told"] == _h || !mt_title_ready() || ANCHOR.get_menu(Menu.Popup) != undefined) { return; }
        _rt.update_told = _h;
        mt_popup("update_by_hand", "Update needed", "Mistria Together " + _h + " is out, but it could not install itself here. Get it from the mod's GitHub page and run its installer.", [["OK"]]);
        return;
    }
    if (_rt[$ "update_told"] == _v) { return; }
    if (!mt_title_ready() || ANCHOR.get_menu(Menu.Popup) != undefined) { return; }
    _rt.update_told = _v;
    mt_popup("update", "Update ready", "Mistria Together " + _v + " goes in when you close the game. Wait about a minute, then start it again.", [
        ["Later"],
        ["Close the game", mt_update_quit],
    ]);
}

function mt_update_quit(_unused = 0) {
    game_end();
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
    if (mt_in_world() ? game_paused() : !mt_title_ready()) { return; }
    _rt.steam_join_seen = _key;
    var _addr = string(_st.join);
    var _locked = false;
    for (var _i = 0; _i < array_length(_st.friends); _i++) {
        if (_st.friends[_i][$ "addr"] == _addr) { _locked = _st.friends[_i][$ "locked"] == true; }
    }
    mt_mp_choose(_addr, _locked, mt_addr_name(_addr));
}

// --- the journal ---------------------------------------------------------------------

// Per frame: a Multiplayer button under the open journal (Escape). The journal makes
// everything on it anew when another of its pages is opened.
function mt_journal_tick() {
    var _j = ANCHOR.get_menu(Menu.Journal);
    if (_j == undefined || _j.close_requested || !_j.canvas.is_unlocked()) { return; }
    var _b = _j[$ "mt_button"];
    if (_b != undefined && !_b.freed) {
        // The journal's pages own the controller's directions: a button of its own, one
        // that no page uses. (Not where the player is choosing keys.)
        var _set = ANCHOR.get_menu(Menu.Settings);
        if ((_set == undefined || _set.active_page != "controls") && INPUT.take_press(InputId.Ride)) { mt_menu_open(); }
        return;
    }
    _b = ANCHOR.nine_slice(_j.canvas)
        .set_align(Align.Center, Align.BottomIn)
        .set_y(-6)
        .set_size(90, 20)
        .set_sprites_from_key("spr_ui_button")
        .add_text_label(mt_menu_text("Multiplayer"), COMMON_LUT, CommonLutIndex.Dark)
        .add_hover_outline()
        .add_glyph(InputId.Ride)
        .set_tap_callback(mt_menu_open);
    _j.mt_button = _b;
}

// What a host can do about the companion's error `_d`.
function mt_host_error_advice(_d) {
    if (string_pos("cannot host", _d) > 0) { return "If another program uses that port, close it; then host again."; }
    if (string_pos("wrong password", _d) > 0) { return "Choose Stop hosting, then Host this farm to change the password."; }
    if (string_pos(" - retrying", _d) > 0) { return "It keeps trying by itself. Choose Stop hosting to give up."; }
    return "Choose Stop hosting, then host again.";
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
