// Mistria Together - MtMenu.gml: the Multiplayer menu.
// SPDX-License-Identifier: GPL-3.0-or-later
//
// Hosting and joining use the game's native menu choices: Multiplayer from the
// title screen, and Multiplayer in the journal (Escape) while playing.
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
    // What was said before this goes out before it.
    try { mt_ipc_flush(); } catch (_ef) { mt_tick_error("flush", _ef); }
    _rt.control_seq += 1;
    _rt.session_asked = {
        seq: _rt.control_seq,
        nonce: irandom(999999999),
        mode: _mode,
        addr: _addr,
        port: mt_default_port(),
        // Hosting: the farm's own password (Host settings); joining: the one
        // remembered for that address.
        password: _mode == "host" ? (_rt[$ "session_password"] ?? "") : mt_join_password(_addr),
        relay: _mode == "host" ? _cfg.relay : "",
        access: _mode == "host" ? (_rt[$ "session_access"] ?? "friends") : "",
    };
    mt_ipc_write_control(json_stringify(_rt.session_asked));
    _rt.menu_mode = _mode;
    if (_mode == "join") { _rt.join_addr = _addr; }
    mt_log("multiplayer menu: " + _mode + (_addr != "" ? " " + _addr : ""));
}

// Ask the companion for something beside the session. The file holds one thing: it
// takes the session along for a companion that has to start anew.
function mt_menu_ask(_what) {
    var _rt = __mt_rt();
    _rt.control_seq += 1;
    _what.seq = _rt.control_seq;
    if (_rt[$ "session_asked"] != undefined) { _what.session = _rt.session_asked; }
    mt_ipc_write_control(json_stringify(_what));
}

// Every menu of this mod sits with its top edge at the same height, high
// enough that its last button is not at the very bottom of the screen. The
// popup's height is only known once its buttons exist, so this runs on its
// first frame.
function mt_menu_place(_popup) {
    if (_popup[$ "mt_placed"] == true) { return; }
    _popup.mt_placed = true;
    var _h = _popup.backplate.get_height();
    // Never past the lower edge: 720p and 1440p have 240 lines, 1080p 270.
    var _room = ANCHOR.screen_canvas.height;
    var _top = max(4, min(floor(_room / 2) - 113, _room - _h - 4));
    _popup.backplate.set_y(_top + floor(_h / 2) - floor(_room / 2));
}

// The press that left a text input is not one for the page it leads back to.
function mt_text_escaped() {
    var _at = __mt_rt()[$ "text_escaped"];
    return _at != undefined && get_timer() - _at < 100000;
}

// Escape (or a controller's back button) presses a page's Back, Close or Cancel
// button (`mt_back`, else the first one), so it goes back one page. In place of the
// game's own listener, which takes the key first and only closes the popup.
function mt_menu_escape(_popup) {
    // One that is fading out still swallows every key, also the next Escape.
    for (var _i = 0; _i < ANCHOR.open_menus.count(); _i++) {
        var _m = ANCHOR.open_menus.get(_i);
        if (_m != _popup && _m.type == Menu.Popup && _m.close_requested) { _m.mutes_input = false; }
    }
    _popup.mt_ours = true;
    _popup.run_exit_listening = method(_popup, function() {
        GLYPH_GUIDE.set_input(InputId.MenuBack, "misc_local/back");
        if (!self.canvas.is_unlocked() || !INPUT.take_press(InputId.MenuBack)) { return; }
        if (mt_text_escaped()) { return; }
        var _b = self[$ "mt_back"] ?? (self.buttons.count() > 0 ? self.buttons.first() : undefined);
        if (_b != undefined && !_b.freed) { ANCHOR.tap_node(_b); } else { self.close(); }
    });
    return _popup;
}

// A page that takes the place of another one is there at once: with both fading, the
// screen flashed bright and the window seemed to close and open. After `spawn`.
function mt_menu_swap(_popup) {
    var _was = false;
    for (var _i = 0; _i < ANCHOR.open_menus.count(); _i++) {
        var _m = ANCHOR.open_menus.get(_i);
        if (_m == _popup || _m.type != Menu.Popup || !_m.close_requested || _m[$ "mt_ours"] != true || _m.free_requested) { continue; }
        // Closed by the press that opened this one, not a while ago.
        if (_m.canvas == undefined || _m.canvas.get_alpha() < 0.99) { continue; }
        if (_m.internal_chain != undefined) { CHAINS.cancel_chain(_m.internal_chain); _m.internal_chain = undefined; }
        _m.canvas.set_alpha(0);
        if (_m.background != undefined) { _m.background.out_now(); }
        _was = true;
    }
    if (!_was) { return; }
    if (_popup.internal_chain != undefined) { CHAINS.cancel_chain(_popup.internal_chain); _popup.internal_chain = undefined; }
    _popup.canvas.set_alpha(1);
    if (_popup.background != undefined) { _popup.background.in_now(); }
}

// A text popup with buttons (first button = Escape): placed like the lists.
function mt_menu_text_popup(_title, _text) {
    var _popup = popup_creator(_title, _text);
    _popup.title.set_think_callback(mt_menu_place, [_popup]);
    return mt_menu_escape(_popup);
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
    // The title screen looks at the helper once a second: seen just now, no need to wait.
    if (!mt_in_world() && _rt[$ "beat_at"] != undefined && get_timer() - _rt.beat_at < MT_MENU_CHECK_MAX) { mt_mp_open("join"); return; }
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
        mt_popup("helper_gone", "Multiplayer", "The Mistria Together helper is not running. It starts again by itself within a few seconds. If it does not, run its installer once.", [["Close"], ["Try again", mt_menu_open]]);
        return;
    }
    _rt.menu_opening = undefined;
    // At the title: the Multiplayer screen. While playing: the panel.
    if (mt_in_world()) { mt_panel_open(); } else { mt_mp_open("join"); }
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
    mt_popup("wallet_confirm", "Money", (_target == "shared" ? "Put everyone's gold together?" : "Split the gold evenly between all players?") + " It happens tomorrow morning.", [
        ["Cancel", mt_farm_settings_open], ["Switch", mt_menu_request_wallet, [_target]],
    ]);
}

function mt_menu_request_wallet(_mode) {
    mt_money_request_mode(_mode);
}

function mt_menu_on_disconnect() {
    var _rt = __mt_rt();
    var _text = mt_farm_is_farmhand() ? "Leave the farm and go back to the title screen?" : "Stop the session?";
    if (mt_is_host() && _rt.online) {
        var _n = array_length(_rt.peer_ids);
        if (_n > 0) { _text = "This ends the session for " + string(_n) + " other player" + (_n == 1 ? "." : "s."); }
    }
    var _what = mt_is_host() || _rt[$ "menu_mode"] == "host" ? "Stop hosting" : "Leave";
    mt_popup("disconnect_confirm", _what, _text, [["Cancel", mt_panel_open], [_what, mt_menu_do_disconnect]]);
}

function mt_menu_do_disconnect() {
    mt_money_report_now();      // the host's ledger gets our last change first
    // A farmhand has no world of its own to stay in: leave to the title.
    if (mt_farm_is_farmhand() && mt_in_world()) {
        mt_farm_save_leaving();
        mt_farm_leave("");
        return;
    }
    mt_menu_set("off");
}

// --- title screen ----------------------------------------------------------

function mt_menu_on_title(_ctx) {
    var _rt = __mt_rt();
    _rt.title_boot = _ctx[$ "from_game"] != true;
    _rt.exit_wrapped = false;
    mt_menu_free_title_button();
    new_chain()
        .append(LinkId.Await, function() {
            var _t = ANCHOR.get_menu(Menu.Title);
            return _t != undefined && _t[$ "button_root"] != undefined && _t[$ "pilot"] != undefined && array_length(_t.pilot.map) > 1;
        })
        .append(LinkId.Function, mt_menu_title_add_button);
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
    _rtl.host_new = undefined;
    _rtl.steam_loop = (_rtl[$ "steam_loop"] ?? 0) + 1;
    mt_steam_title_loop(_rtl.steam_loop);
}

// Seven buttons have to fit where the game has six: a little lower and closer.
#macro MT_TITLE_HEIGHT 20
#macro MT_TITLE_STEP 24

// The game has made its buttons and is about to let them fly in one by one: put
// ours in their row, and in that animation, after New Game.
function mt_menu_title_add_button() {
    var _rt = __mt_rt();
    try {
        var _title = ANCHOR.get_menu(Menu.Title);
        if (_title == undefined || _title[$ "button_root"] == undefined || _title.pilot == undefined) { return; }
        if (_title[$ "mt_multiplayer_button"] != undefined && !_title[$ "mt_multiplayer_button"].freed) { return; }

        var _insert_row = array_is_empty(Setup.save_manager.get_saves_ordered()) ? 1 : 2;
        var _rows = _title.pilot.map;
        if (_insert_row >= array_length(_rows) || array_length(_rows[_insert_row - 1]) == 0) {
            throw "title button list is not in the expected order";
        }
        var _previous = _rows[_insert_row - 1][0];
        var _continue = _insert_row == 2 ? _rows[0][0] : undefined;
        var _button_y = _insert_row * MT_TITLE_STEP;
        var _button = ANCHOR.nine_slice(_title.button_root)
            .set_size(90, MT_TITLE_HEIGHT)
            .set_align(Align.Center, Align.TopIn)
            .set_y(_button_y)
            .set_alpha(0)
            .add_to_pilot(_title.pilot, true)
            .set_sprites_from_key("spr_ui_main_menu_button")
            .set_locked_sprite(spr_ui_main_menu_button_main)
            .set_tap_callback(mt_menu_open)
            .add_text_label(mt_menu_text("Multiplayer"), COMMON_LUT, CommonLutIndex.BlackOnBeige)
            .add_hover_outline(spr_ui_main_menu_button_hover_outline)
            .lock();
        _button.text_label.add_y(-1);

        // Each button is a row of its own: ours goes after New Game.
        _rows = _title.pilot.map;
        for (var _r = array_length(_rows) - 1; _r >= 0; _r--) {
            for (var _c = array_length(_rows[_r]) - 1; _c >= 0; _c--) {
                if (_rows[_r][_c] == _button) { array_delete(_rows[_r], _c, 1); }
            }
            if (array_length(_rows[_r]) == 0) { array_delete(_rows, _r, 1); }
        }
        array_insert(_rows, _insert_row, [_button]);
        for (var _i = 0; _i < array_length(_rows); _i++) {
            var _n = _rows[_i][0];
            if (_n == undefined) { continue; }
            _n.set_height(MT_TITLE_HEIGHT);
            _n.update_width = mt_menu_title_width;
            // Continue has a look of its own at the saves, and calls update_width.
            if (_n != _continue) { _n.set_think_callback(mt_menu_title_width, [_n], true); }
            if (_n == _button) { continue; }
            // The game's animation still counts in its own places.
            _n.mt_shift = _i * MT_TITLE_STEP - _n.get_y();
            _n.set_y(_i * MT_TITLE_STEP);
            _n.mt_set_y = _n.set_y;
            _n.set_y = method(_n, function(_y) { return self.mt_set_y(_y + self.mt_shift); });
        }
        if (_continue != undefined) {
            // It switches itself on every frame, also behind an open window, and then
            // took the clicks meant for what lies over it (the Password button).
            _continue.mt_set_unlocked = _continue.set_unlocked;
            _continue.set_unlocked = method(_continue, function(_on, _personal = true) {
                return self.mt_set_unlocked(_on && self.parent.safe_unlocked, _personal);
            });
        }
        _title.button_position = array_length(_rows) * MT_TITLE_STEP;
        _title.total_height = _title.button_position - MT_TITLE_STEP + MT_TITLE_HEIGHT;
        _title.button_root.set_height(_title.total_height);
        mt_menu_title_fly_in(_title, _button, _previous, _button_y);

        _title.mt_multiplayer_button = _button;
        _rt.title_button = _button;
        _rt.new_game_button = _previous;
        mt_log("Multiplayer button inserted after New Game on the title screen");
    } catch (_e2) {
        mt_warn("could not add Multiplayer to the title screen: " + string(_e2));
    }
}

function mt_menu_title_width(_self) {
    static WIDTH_DATA = fiddle_get("ui/misc/local_adjustments/title_menu_button");
    _self.set_width(WIDTH_DATA[$ local_language()] ?? WIDTH_DATA[$ "default"]);
    _self.hover_outline.set_size(_self.width + 4, _self.height + 4);
}

// The same fade and drop as the game's own buttons, in the same chain, so that a
// player who skips the animation skips ours too.
function mt_menu_title_fly_in(_title, _button, _after, _y) {
    var _chain = _title.chain;
    var _at = -1;
    if (_chain != undefined && _chain.running) {
        for (var _i = 0; _i < array_length(_chain.links); _i++) {
            var _l = _chain.links[_i];
            if (_l.type == LinkId.Function && is_array(_l.args) && array_length(_l.args) == 1 && _l.args[0] == _after) { _at = _i + 1; }
        }
    }
    if (_at < 0) {      // it is over already
        _button.set_alpha(1);
        _button.unlock();
        _button.mt_in = true;
        return;
    }
    _chain.insert(_at, LinkId.Wait);
    _chain.insert(_at + 1, LinkId.Ease, new Ease(EaseId.QuartOut, 0, 1, 12), function(_d, _a, _b) { _b.set_alpha(_a); }, [_button]);
    _chain.insert(_at + 2, LinkId.Ease, new Ease(EaseId.BackOut, _y - 30, _y, 12), function(_d, _a, _b) { _b.set_y(_a); }, [_button]);
    _chain.insert(_at + 3, LinkId.Wait);
    _chain.insert(_at + 4, LinkId.Function, function(_b) { _b.unlock(); _b.mt_in = true; }, [_button]);
}

// The title screen has finished opening. (A window over it locks its buttons, but
// must not hold back an invitation.)
function mt_title_ready() {
    var _b = __mt_rt().title_button;
    return ANCHOR.get_menu(Menu.Title) != undefined && _b != undefined && !_b.freed && _b[$ "mt_in"] == true;
}

function mt_menu_free_title_button() {
    var _rt = __mt_rt();
    if (_rt.title_button == undefined) { return; }
    try { ANCHOR.free_node(_rt.title_button); } catch (_e) {}
    _rt.title_button = undefined;
}
