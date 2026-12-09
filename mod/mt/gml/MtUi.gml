// Mistria Together - MtUi.gml: status HUD, toasts and name tags.
// SPDX-License-Identifier: GPL-3.0-or-later

function mt_ui_init() {
    var _rt = __mt_rt();
    if (_rt[$ "hotkey_registered"] == true) { return; }
    _rt.hotkey_registered = true;
    mt_ui_bind_menu_key(mt_config().menu_key);
}

// MMAPI cannot take a binding back, so every key chosen in this run stays
// registered, and only the one the config names does anything.
function mt_ui_bind_menu_key(_name) {
    var _rt = __mt_rt();
    if (_rt[$ "bound_keys"] == undefined) { _rt.bound_keys = []; }
    for (var _i = 0; _i < array_length(_rt.bound_keys); _i++) {
        if (_rt.bound_keys[_i] == _name) { return; }
    }
    var _binding = mmapi_hotkey_binding_from_name(_name);
    if (_binding == undefined) { return; }
    array_push(_rt.bound_keys, _name);
    mmapi_hotkey_register_binding(_binding, method({ key: _name }, function() {
        if (mt_config().menu_key == key) { mt_ui_on_menu_key(); }
    }));
}

// The keys Settings steps through. Any other key or chord can still be written
// into the config file; stepping from one of those starts at the first.
function mt_ui_next_menu_key(_current) {
    var _keys = ["F5", "F6", "F7", "F8", "F9", "F10", "F11"];
    for (var _i = 0; _i < array_length(_keys); _i++) {
        if (_keys[_i] == _current) { return _keys[(_i + 1) % array_length(_keys)]; }
    }
    return _keys[0];
}

function mt_ui_on_menu_key() {
    // Not on top of another menu, cutscene or popup.
    if (!mt_in_world() || game_paused()) { return; }
    mt_menu_open();
}

// A toast in the game's own notification stack. Logged too, so a bug report
// (and the test rig) shows what the player was told.
function mt_ui_toast(_text) {
    try {
        if (instance_exists(obj_ari)) {
            create_notification(ANCHOR.wrap_for_local(string(_text)));
            mt_log("toast: " + string(_text));
        }
    } catch (_e) {}
}

// Nothing on screen says how to reach the Multiplayer panel: the first time
// this game is online and free to play, a notice names the key. Once per game
// process, not at every reconnect.
function mt_ui_tick_key_hint() {
    var _rt = __mt_rt();
    if (_rt[$ "key_hint"] == true || game_paused()) { return; }
    _rt.key_hint = true;
    mt_ui_toast(string(mt_config().menu_key) + " opens the Multiplayer panel");
}

// The game's fonts are palette-indexed: text has to be drawn through a colour
// lookup table or it comes out as raw red indices.
function mt_ui_text_begin(_lut_index) {
    draw_set_font(ANCHOR.get_text_font());
    var _uvs = sprite_get_uvs(COMMON_LUT, 0);
    shader_set_texture("u_LutTexture", COMMON_LUT, 0, "u_LutTexelSize");
    gpu_set_draw_kind(DrawKind.AnchorText, _uvs[0], _uvs[1], _lut_index);
}

function mt_ui_text_end() {
    gpu_reset_draw_kind();
}

// Drawn from a ghost's draw event, so coordinates are world pixels.
function mt_ui_draw_name_tag(_name, _x, _y) {
    mt_ui_text_begin(CommonLutIndex.WhitePureBlack);
    var _w = string_width(_name);
    draw_text_with_color(floor(_x - _w * 0.5), floor(_y), _name, 1.0, 1.0, c_white, 1.0);
    mt_ui_text_end();
}

// The HUD sits in the top-left corner next to the energy bar and must never run
// across the screen: clip long text.
function mt_ui_fit(_text, _max = 24) {
    _text = string(_text);
    if (string_length(_text) <= _max) { return _text; }
    return string_copy(_text, 1, _max - 3) + "...";
}

// ui.draw_gui event: ctx is the display's asset_resize() value.
function mt_ui_draw_gui(_scale) {
    var _rt = __mt_rt();
    if (!_rt.ready || !_rt.in_world) { return; }
    // No permanent status (DESIGN.md section 10): only "Paused by <host>"
    // while the session is paused, and who is ready while someone waits for
    // the night. Everything else is a toast or a popup.
    var _paused_line = (_rt.online && mt_world_paused_by_host());
    var _nt = mt_night_state();
    var _waiting = _rt.online && (_nt.bed || _nt.held || array_length(_nt.ready_ids) > 0);
    if (!_paused_line && !_waiting) { return; }
    try {
        var _s = is_numeric(_scale) ? _scale : 1;
        var _lines = [];
        if (_paused_line) { array_push(_lines, "Paused by " + (mt_is_host() ? string(ARI.name) : mt_peer_name(_rt.host_id))); }
        if (_waiting) {
            var _ids = _rt.peer_ids;
            for (var _i = 0; _i < array_length(_ids); _i++) {
                var _peer = _rt.peers[$ string(_ids[_i])];
                if (_peer == undefined) { continue; }
                // Clip the name first so the ping always fits on the line.
                var _line = (_peer.id == _rt.host_id ? "* " : "  ") + mt_ui_fit(_peer.name, 12);
                var _on = false;
                for (var _r = 0; _r < array_length(_nt.ready_ids); _r++) { if (_nt.ready_ids[_r] == _peer.id) { _on = true; } }
                _line += _on ? " ready" : " waiting";
                array_push(_lines, _line);
            }
        }
        // Draw in the UI's own pixel scale, like the rest of the HUD.
        var _out = window_get_output_dimensions();
        draw_camera_override_camera(0, 0, _out[0] / _s, _out[1] / _s);
        mt_ui_text_begin(CommonLutIndex.WhitePureBlack);
        var _x = 6;
        var _y = 24;
        for (var _m = 0; _m < array_length(_lines); _m++) {
            draw_text_with_color(_x, _y + _m * 10, mt_ui_fit(_lines[_m], 30), 1.0, 1.0, c_white, 1.0);
        }
        mt_ui_text_end();
        draw_camera_override_camera(0, 0, _out[0], _out[1]);
    } catch (_e) {
        mmapi_warn_rate_limited("mt_hud", MT_MOD, "hud draw failed: " + string(_e));
        try {
            var _o = window_get_output_dimensions();
            draw_camera_override_camera(0, 0, _o[0], _o[1]);
            mt_ui_text_end();
        } catch (_e2) {}
    }
}
