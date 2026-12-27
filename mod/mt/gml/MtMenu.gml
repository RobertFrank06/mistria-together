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
        // Hosting: the farm's own password (Host settings); joining: the one
        // remembered for that address.
        password: _mode == "host" ? (_rt[$ "session_password"] ?? "") : mt_join_password(_addr),
        relay: _mode == "host" ? _cfg.relay : "",
    }));
    _rt.menu_mode = _mode;
    if (_mode == "join") { _rt.join_addr = _addr; }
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

// Microseconds: longer than both looks of mt_menu_open_check together.
#macro MT_MENU_CHECK_MAX 3000000

// Changes with every status the companion writes ("" = no status file).
function mt_menu_beat() {
    var _link = mt_menu_link();
    return _link == undefined ? "" : _link.epoch + "/" + string(_link[$ "hb"]);
}

// A killed or crashed companion leaves link.json behind, so the file alone does
// not show that it is running: its heartbeat has to move. In the world the
// tick already watches it; on the title screen we look twice.
function mt_menu_open(_unused = undefined) {
    var _rt = __mt_rt();
    if (_rt.dir == undefined) { mt_ipc_init(); }
    if (mt_in_world() && _rt.link_alive) { mt_panel_open(); return; }
    // Pressed twice. A time and not a flag: leaving the world drops the check
    // below, and the button must not stay dead for it.
    if (_rt[$ "menu_opening"] != undefined && get_timer() - _rt.menu_opening < MT_MENU_CHECK_MAX) { return; }
    _rt.menu_opening = get_timer();
    // The companion stops publishing after a long idle time on the title
    // screen. Give it a sign of life before looking.
    _rt.game_wake = (_rt[$ "game_wake"] ?? 0) + 1;
    mt_ipc_write_game(true);
    new_chain()
        .join(LinkId.Timer, 30)
        .append(LinkId.Function, mt_menu_open_check, [mt_menu_beat(), 0]);
}

function mt_menu_open_check(_before, _tries) {
    var _rt = __mt_rt();
    var _now = mt_menu_beat();
    if (_now == "" || _now == _before) {
        // A busy machine may be slow: look once more before giving up.
        if (_tries == 0) {
            new_chain()
                .join(LinkId.Timer, 60)
                .append(LinkId.Function, mt_menu_open_check, [_before, 1]);
            return;
        }
        _rt.menu_opening = undefined;
        mt_menu_notice("Multiplayer", "The Mistria Together helper is not running. Run its installer once (it then starts by itself), and try again.");
        return;
    }
    _rt.menu_opening = undefined;
    // At the title: the Multiplayer screen. While playing: the panel.
    if (mt_in_world()) { mt_panel_open(); } else { mt_mp_open("join"); }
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
    // Pressed again: only the newest press waits for the answer.
    _rt.report_gen = (_rt[$ "report_gen"] ?? 0) + 1;
    mt_ui_toast("Writing the bug report...");
    new_chain().join(LinkId.Timer, 15).append(LinkId.Function, mt_menu_report_poll, [_rt.report_gen]);
}

function mt_menu_report_poll(_gen) {
    var _rt = __mt_rt();
    if (_gen != _rt.report_gen) { return; }
    var _path = _rt.dir + "/report.json";
    try {
        if (file_exists(_path)) {
            var _r = try_read_json_file(_path, undefined, false);
            file_delete(_path);
            if (is_struct(_r) && _r[$ "ok"] == true) {
                mt_log("bug report written: " + string(_r.path));
                mt_menu_notice("Bug report", "Saved to " + string(_r.path) + ". Attach this file to your bug report. No saves or passwords are in it; its logs name the addresses you joined.");
            } else {
                mt_menu_notice("Bug report", "Could not write the report: " + string(is_struct(_r) ? _r[$ "error"] : "no answer"));
            }
            return;
        }
    } catch (_e) {
        mmapi_warn_rate_limited("mt_menu_report", MT_MOD, "bug report: " + string(_e));
    }
    _rt.report_polls += 1;
    // A request sent just before the game re-paired with its companion is
    // lost with that pairing's messages: ask again (one ZIP is enough).
    if (_rt.report_polls == 12 || _rt.report_polls == 24) {
        mt_send_link({ t: "logs" });
        mt_ipc_flush();
    }
    if (_rt.report_polls > 40) {
        mt_log("the companion did not answer the bug report request");
        mt_menu_notice("Bug report", "The companion did not answer. Run \"mistria-together logs\" in a terminal to write the report instead.");
        return;
    }
    new_chain().join(LinkId.Timer, 15).append(LinkId.Function, mt_menu_report_poll, [_gen]);
}

function mt_menu_toggle_mines(_on) {
    mt_mines_host_set(_on);
    mt_ui_toast("Shared mines " + (_on ? "on" : "off") + " (applies to the next trip into the mines)");
    mt_farm_settings_open();
}

// Shared town rank on or off (DESIGN.md section 3); a shared rank raises the
// lower players at once. Remembered with the farm.
function mt_menu_toggle_rank(_separate) {
    mt_farm_state().rank_separate = _separate;
    mt_ui_toast(_separate ? "Town rank: each player has their own" : "Town rank: shared by the farm");
    mt_farm_settings_open();
}

// Asks before switching: the change only takes effect the next morning.
function mt_menu_wallet_confirm(_target) {
    mt_popup("wallet_confirm", "Wallet", "Switch to the " + _target + " wallet? It takes effect tomorrow morning.", [
        ["Cancel", mt_farm_settings_open], ["Switch", mt_menu_request_wallet, [_target]],
    ]);
}

function mt_menu_request_wallet(_mode) {
    mt_money_request_mode(_mode);
}

function mt_menu_toggle_pause(_unused = 0) {
    mt_world_set_pause(!mt_world_state().st_paused);
    mt_panel_open();
}

function mt_menu_on_disconnect() {
    var _rt = __mt_rt();
    var _text = mt_farm_is_farmhand() ? "Leave the farm and go back to the title screen?" : "Stop the session?";
    if (mt_is_host() && _rt.online) {
        var _n = array_length(_rt.peer_ids);
        _text = "This ends the session for " + string(_n) + (_n == 1 ? " player." : " players.");
    }
    var _what = mt_is_host() || _rt[$ "menu_mode"] == "host" ? "Stop hosting" : "Leave";
    mt_popup("disconnect_confirm", _what, _text, [["Cancel"], [_what, mt_menu_do_disconnect]]);
}

function mt_menu_do_disconnect() {
    mt_money_report_now();      // the host's ledger gets our last change first
    // A farmhand has no world of its own to stay in: leave to the title.
    if (mt_farm_is_farmhand() && mt_in_world()) {
        mt_farm_save_leaving();
        mt_farm_leave("You left the farm.");
        return;
    }
    mt_menu_set("off");
}

// --- title screen ----------------------------------------------------------

function mt_menu_on_title(_ctx) {
    var _rt = __mt_rt();
    _rt.title_boot = _ctx[$ "from_game"] != true;
    _rt.exit_wrapped = false;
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
    var _rtl = __mt_rt();
    _rtl.steam_loop = (_rtl[$ "steam_loop"] ?? 0) + 1;
    mt_steam_title_loop(_rtl.steam_loop);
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
        _rt.new_game_button = _previous;
        mt_log("Multiplayer button inserted after New Game on the title screen");

        // Developer-only menu smoke modes keep the title screen open and show
        // one page so the isolated rig can compile and instantiate each UI.
        var _dev_mode = mt_dev_state().mode;
        switch (_dev_mode) {
            case "menu-main": mt_mp_open("join"); break;
            case "menu-join": mt_mp_open("join"); break;
            case "menu-host": mt_mp_open("host"); break;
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
