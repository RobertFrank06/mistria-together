// Mistria Together - MtMenu.gml: the Multiplayer menu.
// SPDX-License-Identifier: GPL-3.0-or-later
//
// Hosting and joining use the game's native menu choices: Multiplayer from the
// title screen, and F9 while playing.
// The choice is written to <ipc dir>/control.json, which the background
// companion obeys; what the companion knows (its state, and the games it has
// found on the local network) comes back in link.json.

// The port the companion uses when none is given. The test rig overrides it
// (with the same variable the companion reads) to run beside a real companion.
function mt_default_port() {
    var _rt = __mt_rt();
    if (_rt[$ "default_port"] == undefined) {
        var _p = 7777;
        try {
            var _env = environment_get_variable("MISTRIA_TOGETHER_DEFAULT_PORT");
            if (is_string(_env) && _env != "") { _p = real(_env); }
        } catch (_e) {}
        _rt.default_port = _p;
    }
    return _rt.default_port;
}

function mt_menu_text(_text) {
    return ANCHOR.wrap_for_local(string(_text));
}

// A fresh look at the companion's status file. undefined = not running.
function mt_menu_link() {
    var _rt = __mt_rt();
    if (_rt.dir == undefined) { return undefined; }
    var _path = _rt.dir + "/link.json";
    try {
        if (!file_exists(_path)) { return undefined; }
        var _link = try_read_json_file(_path, undefined, false);
        if (is_struct(_link) && is_string(_link[$ "epoch"])) { return _link; }
    } catch (_e) {}
    return undefined;
}

// Tell the companion what to do: "off", "host" or "join".
function mt_menu_set(_mode, _addr = "") {
    var _rt = __mt_rt();
    var _cfg = mt_config();
    _rt.control_seq += 1;
    mt_ipc_write("control.json", json_stringify({
        seq: _rt.control_seq,
        nonce: irandom(999999999),
        mode: _mode,
        addr: _addr,
        port: mt_default_port(),
        password: _cfg.password,
        relay: _mode == "host" ? _cfg.relay : "",
    }));
    _rt.menu_mode = _mode;
    if (_mode == "join" && _addr != "" && _addr != _cfg.last_address) {
        _cfg.last_address = _addr;
        mmapi_config_write(MT_MOD, MT_CONFIG_VERSION, _cfg);
    }
    mt_log("multiplayer menu: " + _mode + (_addr != "" ? " " + _addr : ""));
}

// Every menu of this mod sits with its top edge at the same height, high
// enough that its last button is not at the very bottom of the screen. The
// popup's height is only known once its buttons exist, so this runs on its
// first frame.
function mt_menu_place(_popup) {
    if (_popup[$ "mt_placed"] == true) { return; }
    _popup.mt_placed = true;
    var _h = _popup.backplate.get_height();
    _popup.backplate.set_y(floor(_h / 2) - 113);
}

// List-style menu: placed as above, and Escape (or a controller's back button) closes it.
function mt_menu_list(_title) {
    var _menu = new MultipleChoicePopup(_title);
    _menu.popup.title.set_think_callback(mt_menu_list_think, [_menu.popup]);
    return _menu;
}

function mt_menu_list_think(_popup) {
    mt_menu_place(_popup);
    if (!_popup.canvas.is_unlocked() || ANCHOR.get_menu(Menu.Popup) != _popup) { return; }
    if (!INPUT.take_press(InputId.MenuBack)) { return; }
    _popup.lock();
    new_chain()
        .append(LinkId.Ease, new Ease(EaseId.QuartOut, 1, 0, 12), function(_, a, popup) {
            popup.canvas.set_alpha(a);
        }, [_popup])
        .append(LinkId.Function, function(popup) { popup.close(); }, [_popup]);
}

// A text popup with buttons (first button = Escape): placed like the lists.
function mt_menu_text_popup(_title, _text) {
    var _popup = popup_creator(_title, _text);
    _popup.title.set_think_callback(mt_menu_place, [_popup]);
    return _popup;
}

function mt_menu_notice(_title, _text) {
    var _popup = mt_menu_text_popup(mt_menu_text(_title), mt_menu_text(_text));
    _popup.create_button(mt_menu_text("OK"));
    _popup.spawn();
}

function mt_menu_save_config() {
    mmapi_config_write(MT_MOD, MT_CONFIG_VERSION, mt_config());
}

function mt_menu_friends(_page = 0) {
    var _cfg = mt_config();
    var _friends = _cfg.friends;
    var _count = array_length(_friends);
    if (_count == 0) {
        var _empty = mt_menu_text_popup(mt_menu_text("Saved Friends"), mt_menu_text("No saved friends yet. Add a friend's name and hostname or address to join them later."));
        _empty.create_button(mt_menu_text("Back"), mt_menu_join_menu);
        _empty.create_button(mt_menu_text("Add Friend"), mt_menu_add_friend);
        _empty.spawn();
        return;
    }

    var _per_page = 3;
    var _pages = ceil(_count / _per_page);
    _page = clamp(_page, 0, _pages - 1);
    var _start = _page * _per_page;
    var _end = min(_start + _per_page, _count);
    var _menu = mt_menu_list(mt_menu_text("Saved Friends"));
    for (var _i = _start; _i < _end; _i++) {
        var _f = _friends[_i];
        var _label = string(_f.name);
        if (string_length(_label) > 16) { _label = string_copy(_label, 1, 13) + "..."; }
        _menu.option(mt_menu_text(_label), mt_menu_friend_selected, [_i]);
    }
    if (_page > 0) { _menu.option(mt_menu_text("Previous"), mt_menu_friends, [_page - 1]); }
    if (_end < _count) { _menu.option(mt_menu_text("Next"), mt_menu_friends, [_page + 1]); }
    _menu.option(mt_menu_text("Back"), mt_menu_join_menu);
}

function mt_menu_add_friend(_unused = 0) {
    text_input_popup(mt_menu_text("Friend's name"), "", 32, mt_menu_friend_name_entered);
}

function mt_menu_friend_name_entered(_name) {
    _name = string_trim(string(_name));
    if (_name == "" || string_length(_name) > 32) {
        mt_menu_notice("Friends", "Enter a name up to 32 characters long.");
        return;
    }
    __mt_rt().pending_friend_name = _name;
    text_input_popup(mt_menu_text("Host name or address"), "", 253, mt_menu_friend_address_entered);
}

function mt_menu_friend_address_entered(_address, _name) {
    _name = __mt_rt().pending_friend_name;
    __mt_rt().pending_friend_name = undefined;
    _name = string_trim(string(_name));
    _address = string_trim(string(_address));
    var _friends = mt_config().friends;
    if (_address == "" || string_length(_address) > 253) {
        mt_menu_notice("Friends", "Enter a hostname or IP address up to 253 characters long.");
        return;
    }
    for (var _i = 0; _i < array_length(_friends); _i++) {
        var _f = _friends[_i];
        if (is_struct(_f) && string_lower(_f.name) == string_lower(_name)) {
            mt_menu_notice("Friends", "A friend with that name is already saved.");
            return;
        }
    }
    array_push(_friends, { name: _name, address: _address });
    mt_menu_save_config();
    mt_menu_friends();
}

function mt_menu_friend_selected(_index) {
    var _friends = mt_config().friends;
    if (_index < 0 || _index >= array_length(_friends)) { return; }
    var _f = _friends[_index];
    var _menu = mt_menu_list(mt_menu_text(_f.name));
    _menu.option(mt_menu_text("Join"), mt_menu_friend_join, [_index]);
    _menu.option(mt_menu_text("Remove"), mt_menu_friend_remove, [_index]);
    _menu.option(mt_menu_text("Back"), mt_menu_friends, [floor(_index / 3)]);
}

function mt_menu_friend_join(_index) {
    var _friends = mt_config().friends;
    if (_index < 0 || _index >= array_length(_friends)) { return; }
    var _f = _friends[_index];
    mt_menu_join_address(_f.address);
}

function mt_menu_friend_remove(_index) {
    var _friends = mt_config().friends;
    if (_index < 0 || _index >= array_length(_friends)) { return; }
    array_delete(_friends, _index, 1);
    mt_menu_save_config();
    mt_menu_friends();
}

// Back returns to where Settings was opened from: the Options menu during a
// session, the main menu otherwise. (No type checks: the game's GML runtime
// does not provide every function, and is_callable is one it lacks.)
function mt_menu_settings(_unused = 0) {
    var _back = __mt_rt().online ? mt_menu_options : mt_menu_main;
    var _cfg = mt_config();
    var _menu = mt_menu_list(mt_menu_text("Multiplayer Settings"));
    _menu.option(mt_menu_text("HUD " + (_cfg.show_hud ? "On" : "Off")), mt_menu_toggle_hud);
    _menu.option(mt_menu_text("Names " + (_cfg.name_tags ? "On" : "Off")), mt_menu_toggle_names);
    _menu.option(mt_menu_text("Smoothing: " + string(_cfg.smoothing_frames)), mt_menu_smoothing);
    _menu.option(mt_menu_text("Password " + (_cfg.password == "" ? "None" : "Set")), mt_menu_change_password);
    _menu.option(mt_menu_text("Host through a relay: " + (_cfg.relay == "" ? "Off" : _cfg.relay)), mt_menu_change_relay);
    _menu.option(mt_menu_text("Back"), _back);
}

function mt_menu_toggle_hud(_unused = 0) {
    var _cfg = mt_config(); _cfg.show_hud = !_cfg.show_hud;
    __mt_rt().hud_visible = _cfg.show_hud;
    mt_menu_save_config(); mt_menu_settings();
}

function mt_menu_toggle_names(_unused = 0) {
    var _cfg = mt_config(); _cfg.name_tags = !_cfg.name_tags;
    mt_menu_save_config(); mt_menu_settings();
}

function mt_menu_smoothing(_unused = 0) {
    var _cfg = mt_config();
    var _steps = [4, 7, 10, 15, 20, 30];
    var _next = _steps[0];
    for (var _i = 0; _i < array_length(_steps); _i++) {
        if (_steps[_i] > _cfg.smoothing_frames) { _next = _steps[_i]; break; }
    }
    _cfg.smoothing_frames = _next;
    mt_ui_toast("Other players are drawn " + string(_next) + " frames behind real time");
    mt_menu_save_config(); mt_menu_settings();
}

function mt_menu_change_password(_unused = 0) {
    // Not prefilled: the current password is not shown in clear text.
    text_input_popup(mt_menu_text("New password (empty clears it)"), "", 64, mt_menu_password_entered);
}

// W6: hosting through a relay server (the terminal `host --relay` is gone).
function mt_menu_change_relay(_unused = 0) {
    text_input_popup(mt_menu_text("Relay server address (empty = host from this computer)"), mt_config().relay, 253, mt_menu_relay_entered);
}

function mt_menu_relay_entered(_addr) {
    mt_config().relay = string_trim(string(_addr));
    mt_menu_save_config();
    mt_ui_toast(mt_config().relay == "" ? "Hosting from this computer." : "Hosting through " + mt_config().relay + " from the next time you host.");
    mt_menu_settings();
}

function mt_menu_password_entered(_password) {
    mt_config().password = string(_password);
    mt_menu_save_config();
    mt_ui_toast("Password saved. It applies the next time you host or join.");
    mt_menu_settings();
}

function mt_menu_open(_retried = false) {
    var _rt = __mt_rt();
    if (_rt.dir == undefined) { mt_ipc_init(); }
    var _link = mt_menu_link();
    if (_link == undefined && _retried != true) {
        // The companion stops publishing after a long idle time on the title
        // screen. Give it a sign of life and look again before complaining.
        _rt.game_wake = (_rt[$ "game_wake"] ?? 0) + 1;
        mt_ipc_write_game(true);
        new_chain()
            .join(LinkId.Timer, 45)
            .append(LinkId.Function, mt_menu_open_retry);
        return;
    }
    if (_link == undefined) {
        mt_menu_notice("Multiplayer", "The Mistria Together helper is not running. Run its installer once (it then starts by itself), and try again.");
        return;
    }
    var _mode = is_string(_link[$ "mode"]) ? _link.mode : "off";
    if (_mode == "off" && _rt.menu_mode != "off") {
        // We asked a moment ago and the helper has not caught up yet.
        _mode = _rt.menu_mode;
    }
    if (_mode == "off") {
        mt_menu_main();
        return;
    }
    var _text = "";
    if (_rt.online) {
        var _count = array_length(_rt.peer_ids) + 1;
        _text = mt_is_host()
            ? "You are hosting. " + string(_count) + (_count == 1 ? " player" : " players") + " online."
            : "You are playing on " + mt_peer_name(_rt.host_id) + "'s farm.";
    } else if (_mode == "host") {
        _text = mt_in_world() ? "Starting to host..." : "Hosting starts as soon as you load a save.";
    } else {
        var _detail = is_string(_link[$ "detail"]) ? _link.detail : "";
        _text = mt_in_world()
            ? "Joining " + string(_link[$ "addr"]) + "..." + (_link[$ "state"] == "error" ? " (" + _detail + ")" : "")
            : "You join " + string(_link[$ "addr"]) + " as soon as you load a save.";
    }
    if (_mode == "host") {
        var _hosts = _link[$ "hosts"];
        if (is_array(_hosts) && array_length(_hosts) > 0) {
            _text += " Others can join: ";
            for (var _h = 0; _h < array_length(_hosts); _h++) { _text += (_h > 0 ? ", " : "") + string(_hosts[_h]); }
            _text += ".";
        } else if (_rt.online) {
            _text += " Others on your network find you by themselves; over the internet they need your address.";
        }
    }
    var _status = mt_menu_text_popup(mt_menu_text("Multiplayer"), mt_menu_text(_text));
    _status.create_button(mt_menu_text("Close"));
    _status.create_button(mt_menu_text("Options"), mt_menu_options);
    _status.spawn();
}

function mt_menu_open_retry() {
    mt_menu_open(true);
}

// What the status popup's Options button opens.
function mt_menu_options(_unused = 0) {
    var _rt = __mt_rt();
    var _menu = mt_menu_list(mt_menu_text("Multiplayer"));
    if (mt_is_host() && _rt.online) {
        var _mines_on = mt_world_state().mines;
        _menu.option(mt_menu_text("Mines: " + (_mines_on ? "On" : "Off")), mt_menu_toggle_mines, [!_mines_on]);
        var _paused = mt_world_state().st_paused;
        _menu.option(mt_menu_text(_paused ? "Resume game" : "Pause game"), mt_menu_toggle_pause);
        var _wm = mt_money_state();
        var _target = (_wm.pending != "" ? _wm.pending : _wm.mode) == "shared" ? "separate" : "shared";
        var _current = _wm.mode == "shared" ? "shared" : "separate";
        _menu.option(mt_menu_text("Wallet: " + _current), mt_menu_wallet_confirm, [_target]);
    }
    _menu.option(mt_menu_text("Settings"), mt_menu_settings);
    _menu.option(mt_menu_text("Copy logs for a bug report"), mt_menu_copy_logs);
    _menu.option(mt_menu_text("Disconnect"), mt_menu_on_disconnect);
    _menu.option(mt_menu_text("Back"), mt_menu_open);
}


function mt_menu_main(_unused = 0) {
    var _menu = mt_menu_list(mt_menu_text("Multiplayer"));
    if (!__mt_rt().online) {
        _menu.option(mt_menu_text("Join"), mt_menu_join_menu);
        _menu.option(mt_menu_text("Host"), mt_menu_on_host);
    }
    _menu.option(mt_menu_text("Settings"), mt_menu_settings);
    _menu.option(mt_menu_text("Copy logs for a bug report"), mt_menu_copy_logs);
}

// W2: the companion writes a ZIP of the logs to the desktop (or downloads)
// folder and answers with report.json in the exchange folder.
function mt_menu_copy_logs(_unused = 0) {
    var _rt = __mt_rt();
    var _fallback = "Run \"mistria-together logs\" in a terminal to write the report instead.";
    if (!_rt.link_alive || _rt.dir == undefined) {
        mt_menu_notice("Bug report", "The companion is not running. " + _fallback);
        return;
    }
    try { if (file_exists(_rt.dir + "/report.json")) { file_delete(_rt.dir + "/report.json"); } } catch (_e) {}
    mt_send_link({ t: "logs" });
    mt_ipc_flush();
    _rt.report_polls = 0;
    mt_ui_toast("Writing the bug report...");
    new_chain().join(LinkId.Timer, 15).append(LinkId.Function, mt_menu_report_poll);
}

function mt_menu_report_poll() {
    var _rt = __mt_rt();
    var _path = _rt.dir + "/report.json";
    try {
        if (file_exists(_path)) {
            var _r = try_read_json_file(_path, undefined, false);
            file_delete(_path);
            if (is_struct(_r) && _r[$ "ok"] == true) {
                mt_log("bug report written: " + string(_r.path));
                mt_menu_notice("Bug report", "Saved to " + string(_r.path) + ". Attach this file to your bug report. It holds no saves and no password.");
            } else {
                mt_menu_notice("Bug report", "Could not write the report: " + string(is_struct(_r) ? _r[$ "error"] : "no answer"));
            }
            return;
        }
    } catch (_e) {
        mmapi_warn_rate_limited("mt_menu_report", MT_MOD, "bug report: " + string(_e));
    }
    _rt.report_polls += 1;
    if (_rt.report_polls > 40) {
        mt_menu_notice("Bug report", "The companion did not answer. Run \"mistria-together logs\" in a terminal to write the report instead.");
        return;
    }
    new_chain().join(LinkId.Timer, 15).append(LinkId.Function, mt_menu_report_poll);
}

function mt_menu_join_menu(_unused = 0) {
    // With a solo save loaded there is nothing to pick: say so at once.
    if (mt_in_world() && !mt_farm_is_farmhand()) {
        mt_menu_notice("Multiplayer", "To join a farm, go to the title screen and choose Multiplayer, then Join. Your own saves are never used for joining.");
        return;
    }
    var _menu = mt_menu_list(mt_menu_text("Join Multiplayer"));
    _menu.option(mt_menu_text("Nearby Games"), mt_menu_nearby);
    _menu.option(mt_menu_text("Saved Friends"), mt_menu_friends);
    _menu.option(mt_menu_text("Add Friend"), mt_menu_add_friend);
    _menu.option(mt_menu_text("Direct Join"), mt_menu_direct_join);
    _menu.option(mt_menu_text("Back"), mt_menu_main);
}

function mt_menu_on_host() {
    if (mt_farm_is_farmhand()) {
        mt_menu_notice("Multiplayer", "A farmhand character cannot host. Host with your own farm from the title screen.");
        return;
    }
    mt_menu_set("host");
    if (!mt_in_world()) {
        mt_menu_notice("Multiplayer", "Hosting starts as soon as you load a save. Others on your network will find you by themselves; over the internet they need your address.");
    }
}

function mt_menu_toggle_mines(_on) {
    mt_mines_host_set(_on);
    mt_ui_toast("Shared mines " + (_on ? "on" : "off") + " (applies to the next trip into the mines)");
    mt_menu_options();
}

// Asks before switching: the change only takes effect the next morning.
function mt_menu_wallet_confirm(_target) {
    var _popup = mt_menu_text_popup(mt_menu_text("Wallet"), mt_menu_text("Switch to the " + _target + " wallet? It takes effect tomorrow morning."));
    _popup.create_button(mt_menu_text("Cancel"));
    _popup.create_button(mt_menu_text("Switch"), mt_menu_request_wallet, [_target]);
    _popup.spawn();
}

function mt_menu_request_wallet(_mode) {
    mt_money_request_mode(_mode);
}

function mt_menu_toggle_pause(_unused = 0) {
    mt_world_set_pause(!mt_world_state().st_paused);
}

function mt_menu_on_disconnect() {
    var _rt = __mt_rt();
    var _text = "Leave the session?";
    if (mt_is_host() && _rt.online) {
        var _n = array_length(_rt.peer_ids);
        _text = "This ends the session for " + string(_n) + (_n == 1 ? " player." : " players.");
    }
    var _popup = mt_menu_text_popup(mt_menu_text("Disconnect"), mt_menu_text(_text));
    _popup.create_button(mt_menu_text("Cancel"));
    _popup.create_button(mt_menu_text("Disconnect"), mt_menu_do_disconnect);
    _popup.spawn();
}

function mt_menu_do_disconnect() {
    mt_money_report_now();      // the host's ledger gets our last change first
    // A farmhand has no world of its own to stay in: leave to the title.
    if (mt_farm_is_farmhand() && mt_in_world()) {
        mt_farm_leave("You left the farm.");
        return;
    }
    mt_menu_set("off");
}

function mt_menu_direct_join(_unused = 0) {
    text_input_popup(mt_menu_text("Host's address"), mt_config().last_address, 253, mt_menu_join_address);
}

// Show a bounded page of discoveries so large networks cannot push the menu
// outside the screen. Companion discovery refreshes independently.
function mt_menu_nearby(_page = 0) {
    var _link = mt_menu_link();
    if (_link == undefined) {
        mt_menu_notice("Multiplayer", "The Mistria Together helper is not running. Run its installer once (it then starts by itself), and try again.");
        return;
    }
    var _lan = is_array(_link[$ "lan"]) ? _link.lan : [];
    var _count = array_length(_lan);
    if (_count == 0) {
        var _empty = mt_menu_text_popup(mt_menu_text("Nearby Games"), mt_menu_text("No nearby games found. Try again or choose a saved friend or direct address."));
        _empty.create_button(mt_menu_text("Back"), mt_menu_join_menu);
        _empty.create_button(mt_menu_text("Refresh"), mt_menu_nearby, [0]);
        _empty.spawn();
        return;
    }

    var _per_page = 3;
    var _pages = ceil(_count / _per_page);
    _page = clamp(_page, 0, _pages - 1);
    var _start = _page * _per_page;
    var _end = min(_start + _per_page, _count);
    var _menu = mt_menu_list(mt_menu_text("Nearby Games"));
    for (var _i = _start; _i < _end; _i++) {
        var _game = _lan[_i];
        var _players = _game[$ "players"];
        // Farm name first, clipped before the lock marker and player count are
        // added, so a long name cannot push them off the line.
        var _farm = _game[$ "farm"];
        var _label = (is_string(_farm) && _farm != "") ? _farm : string(_game[$ "name"]);
        if (string_length(_label) > 12) { _label = string_copy(_label, 1, 10) + ".."; }
        if (_game[$ "locked"] == true) { _label += " [pw]"; }
        if (is_numeric(_players)) { _label += " (" + string(_players) + ")"; }
        _menu.option(mt_menu_text(_label), mt_menu_join_address, [string(_game[$ "addr"])]);
    }
    if (_page > 0) { _menu.option(mt_menu_text("Previous"), mt_menu_nearby, [_page - 1]); }
    if (_end < _count) { _menu.option(mt_menu_text("Next"), mt_menu_nearby, [_page + 1]); }
    _menu.option(mt_menu_text("Refresh"), mt_menu_nearby, [0]);
    _menu.option(mt_menu_text("Back"), mt_menu_join_menu);
}

function mt_menu_join_address(_addr) {
    _addr = string_trim(string(_addr));
    if (_addr == "") { return; }
    if (!mt_in_world()) {
        // The title screen: find out about the farm, then continue or create
        // the farmhand (MtFarm.gml).
        mt_farm_begin_join(_addr);
        return;
    }
    if (!mt_farm_is_farmhand()) {
        mt_menu_notice("Multiplayer", "To join a farm, go to the title screen and choose Multiplayer, then Join. Your own saves are never used for joining.");
        return;
    }
    mt_menu_set("join", _addr);
}

// --- title screen ----------------------------------------------------------

function mt_menu_on_title(_ctx) {
    var _rt = __mt_rt();
    _rt.title_boot = _ctx[$ "from_game"] != true;
    new_chain()
        .join(LinkId.Timer, 20)
        .append(LinkId.Function, mt_menu_title_setup);
}

function mt_menu_title_setup() {
    var _rt = __mt_rt();
    try {
        if (_rt.dir == undefined) { mt_ipc_init(); }
        mt_config();
        // A fresh start of the game never resumes an old session by itself.
        // Neither does coming back to the title: only a join in progress keeps its mode.
        var _fs = mt_farm_state();
        if (_rt.title_boot || (_fs.joining == "" && !is_struct(_fs.join))) { mt_menu_set("off"); }
        mt_ipc_write_game(true);
    } catch (_e) {
        mt_warn("title setup failed: " + string(_e));
    }
    mt_menu_free_title_button();
    new_chain()
        .append(LinkId.Await, function() {
            var _title = ANCHOR.get_menu(Menu.Title);
            if (_title == undefined || _title[$ "button_root"] == undefined || _title[$ "pilot"] == undefined) { return false; }
            // The game animates its own buttons into place (setting their
            // positions), so wait until that has finished: shifting them
            // earlier would be undone and leave two buttons on top of each other.
            var _map = _title.pilot.map;
            if (array_length(_map) == 0) { return false; }
            for (var _r = 0; _r < array_length(_map); _r++) {
                for (var _c = 0; _c < array_length(_map[_r]); _c++) {
                    var _n = _map[_r][_c];
                    if (_n != undefined && _n.get_alpha() < 1) { return false; }
                }
            }
            return true;
        })
        .append(LinkId.Function, mt_menu_title_add_button);
}

function mt_menu_title_add_button() {
    var _rt = __mt_rt();
    try {
        var _title = ANCHOR.get_menu(Menu.Title);
        if (_title == undefined || _title[$ "button_root"] == undefined || _title.pilot == undefined) { return; }
        if (_title[$ "mt_multiplayer_button"] != undefined && !_title[$ "mt_multiplayer_button"].freed) { return; }

        var _saves = Setup.save_manager.get_saves_ordered();
        var _has_continue = !array_is_empty(_saves);
        var _insert_row = _has_continue ? 2 : 1;
        var _rows = _title.pilot.map;
        if (_insert_row >= array_length(_rows) || array_length(_rows[_insert_row - 1]) == 0) {
            throw "title button list is not in the expected order";
        }

        var _previous = _rows[_insert_row - 1][0];
        var _button_y = _previous.get_y() + _previous.get_height() + 6;
        var _button = ANCHOR.nine_slice(_title.button_root)
            .set_size(90, 24)
            .set_align(Align.Center, Align.TopIn)
            .set_y(_button_y)
            .set_alpha(1)
            .add_to_pilot(_title.pilot, true)
            .set_sprites_from_key("spr_ui_main_menu_button")
            .set_locked_sprite(spr_ui_main_menu_button_main)
            .set_tap_callback(mt_menu_open)
            .add_text_label(mt_menu_text("Multiplayer"), COMMON_LUT, CommonLutIndex.BlackOnBeige)
            .add_hover_outline(spr_ui_main_menu_button_hover_outline)
            .lock();
        _button.text_label.add_y(-1);
        _button.hover_outline.set_size(_button.width + 4, _button.height + 4);
        _button.update_width = function(_self) {
            static WIDTH_DATA = fiddle_get("ui/misc/local_adjustments/title_menu_button");
            _self.set_width(WIDTH_DATA[$ local_language()] ?? WIDTH_DATA[$ "default"]);
            _self.hover_outline.set_size(_self.width + 4, _self.height + 4);
        };
        _button.set_think_callback(_button.update_width, [_button], true);
        _button.unlock();

        // The native title menu adds each button as a one-node pilot row.
        // Insert after New Game and shift the later rows down one slot.
        var _row_count = array_length(_title.pilot.map);
        for (var _row_index = _row_count - 2; _row_index >= _insert_row; _row_index--) {
            var _row = _title.pilot.map[_row_index];
            for (var _col = 0; _col < array_length(_row); _col++) {
                var _node = _row[_col];
                if (_node != undefined) { _node.add_y(_button.height + 6); }
            }
            _title.pilot.map[_row_index + 1] = _row;
        }
        _title.pilot.map[_insert_row] = [_button];
        _title.button_position += _button.height + 6;
        _title.total_height += _button.height + 6;
        _title.button_root.set_height(_title.total_height);

        _title.mt_multiplayer_button = _button;
        _rt.title_button = _button;
        mt_log("Multiplayer button inserted after New Game on the title screen");

        // Developer-only menu smoke modes keep the title screen open and show
        // one page so the isolated rig can compile and instantiate each UI.
        var _dev_mode = mt_dev_state().mode;
        switch (_dev_mode) {
            case "menu-main": mt_menu_main(); break;
            case "menu-join": mt_menu_join_menu(); break;
            case "menu-nearby": mt_menu_nearby(); break;
            case "menu-friends": mt_menu_friends(); break;
            case "menu-settings": mt_menu_settings(); break;
        }
    } catch (_e2) {
        mt_warn("could not add Multiplayer to the title screen: " + string(_e2));
    }
}

function mt_menu_free_title_button() {
    var _rt = __mt_rt();
    if (_rt.title_button == undefined) { return; }
    try { ANCHOR.free_node(_rt.title_button); } catch (_e) {}
    _rt.title_button = undefined;
}
