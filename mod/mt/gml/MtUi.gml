// Mistria Together - MtUi.gml: status HUD, toasts and name tags.
// SPDX-License-Identifier: GPL-3.0-or-later

function mt_ui_init() {
    var _rt = __mt_rt();
    _rt.hud_visible = mt_config().show_hud;
    if (_rt[$ "hotkey_registered"] == true) { return; }
    _rt.hotkey_registered = true;
    var _binding = mmapi_hotkey_binding_from_name(mt_config().menu_key);
    if (_binding != undefined) { mmapi_hotkey_register_binding(_binding, mt_ui_on_menu_key); }
}

function mt_ui_on_menu_key() {
    // Not on top of another menu, cutscene or popup.
    if (!mt_in_world() || game_paused()) { return; }
    mt_menu_open();
}

// A toast in the game's own notification stack.
function mt_ui_toast(_text) {
    try {
        if (instance_exists(obj_ari)) { create_notification(ANCHOR.wrap_for_local(string(_text))); }
    } catch (_e) {}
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

function mt_ui_status_line() {
    var _rt = __mt_rt();
    var _key = mt_config().menu_key;
    if (_rt.online) {
        return mt_is_host() ? "Hosting" : "Playing together";
    }
    switch (_rt.link_state) {
        case "connecting": return "Connecting...";
        case "error":      return string_pos("cannot host", string(_rt.link_detail)) == 1 ? "Cannot host (" + _key + ")" : "Connection problem (" + _key + ")";
        case "hosting":    return "Starting to host...";
        default:           return "Multiplayer: " + _key;
    }
}

// ui.draw_gui event: ctx is the display's asset_resize() value.
function mt_ui_draw_gui(_scale) {
    var _rt = __mt_rt();
    if (!_rt.ready || !_rt.in_world) { return; }
    // A pause by the host is shown even when the HUD itself is switched off.
    var _paused_line = (_rt.online && mt_world_paused_by_host());
    // So is the list of who is ready, while somebody waits in bed or at the summary.
    var _nt = mt_night_state();
    var _waiting = _rt.online && (_nt.bed || _nt.held || array_length(_nt.ready_ids) > 0);
    if (!_rt.hud_visible && !_paused_line && !_waiting) { return; }
    if (!_rt.link_alive && !_rt.online) { return; }   // stay out of the way in single player
    // The reminder of the menu key fades out of the way after a while.
    if (_rt.hud_visible && !_rt.online && _rt.link_state == "idle" && _rt.frame > 60 * 20) { return; }
    try {
        var _s = is_numeric(_scale) ? _scale : 1;
        var _lines = _rt.hud_visible ? [mt_ui_status_line()] : [];
        if (_paused_line) { array_push(_lines, "Paused by " + (mt_is_host() ? string(ARI.name) : mt_peer_name(_rt.host_id))); }
        if (_rt.online && (_rt.hud_visible || _waiting)) {
            var _ids = _rt.peer_ids;
            for (var _i = 0; _i < array_length(_ids); _i++) {
                var _peer = _rt.peers[$ string(_ids[_i])];
                if (_peer == undefined) { continue; }
                // Clip the name first so the ping always fits on the line.
                var _line = (_peer.id == _rt.host_id ? "* " : "  ") + mt_ui_fit(_peer.name, 12);
                if (_waiting) {
                    var _on = false;
                    for (var _r = 0; _r < array_length(_nt.ready_ids); _r++) { if (_nt.ready_ids[_r] == _peer.id) { _on = true; } }
                    _line += _on ? " ready" : " waiting";
                }
                if (_peer.ping >= 0) { _line += "  " + string(round(_peer.ping)) + "ms"; }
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
