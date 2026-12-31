// Mistria Together - MtNet.gml: the session roster and message dispatch.
// SPDX-License-Identifier: GPL-3.0-or-later
//
// Messages arrive as (from, data). `from` is a peer id, or -1 for messages the
// companion itself produced (welcome / join / leave / bye / blob / stat).
// `data.t` names the message type.

function mt_peer(_id) {
    return __mt_rt().peers[$ string(_id)];
}

function mt_peer_name(_id) {
    var _peer = mt_peer(_id);
    if (_peer == undefined) { return "Player " + string(_id); }
    return _peer.name;
}

function mt_net_add_peer(_id, _name) {
    var _rt = __mt_rt();
    if (_id == _rt.self_id) { return undefined; }
    var _key = string(_id);
    var _peer = _rt.peers[$ _key];
    if (_peer != undefined) {
        _peer.name = _name;
        return _peer;
    }
    _peer = {
        id: _id,
        name: _name,
        farm: "",
        ping: -1,
        look: undefined,        // serialized PlayerAnimationAssets
        look_key: "",
        loc: undefined,         // location key the peer is in
        hidden: false,          // the peer is in a scene: not drawn
        state: undefined,       // slow-changing visual state (held item, tool, ...)
        state_key: "",
        inst: undefined,            // obj_mt_player instance while in our room
        buf: [],                // pose samples waiting to be played back
        last_s: -1,             // newest sample sequence seen
        last_pose_frame: 0,
        moving: false,          // between the two newest poses
    };
    _rt.peers[$ _key] = _peer;
    array_push(_rt.peer_ids, _id);
    return _peer;
}

function mt_net_remove_peer(_id) {
    var _rt = __mt_rt();
    var _key = string(_id);
    var _peer = _rt.peers[$ _key];
    if (_peer == undefined) { return; }
    mt_players_destroy_ghost(_peer);
    struct_remove(_rt.peers, _key);
    for (var _i = array_length(_rt.peer_ids) - 1; _i >= 0; _i--) {
        if (_rt.peer_ids[_i] == _id) { array_delete(_rt.peer_ids, _i, 1); }
    }
}

function mt_net_left(_id) {
    try { mt_progress_on_leave(mt_peer(_id)); } catch (_el) {}
    mt_log("player " + string(_id) + " left");
    mt_net_remove_peer(_id);
    mt_night_on_leave(_id);
    mt_money_on_leave(_id);
    mt_items_on_leave(_id);
    mt_sync_on_leave(_id);
}

// The same running game under a new number: its old connection is dead, though the hub
// does not know yet. Until then the old one would hold up the night, keep its chest
// locked and get a share of the shipping box.
function mt_net_back_again(_peer, _run) {
    if (!is_string(_run) || _run == "") { return; }
    _peer.run = _run;
    var _ids = json_parse(json_stringify(__mt_rt().peer_ids));
    for (var _i = 0; _i < array_length(_ids); _i++) {
        var _old = mt_peer(_ids[_i]);
        if (_old != undefined && _old.id != _peer.id && _old[$ "run"] == _run) { mt_net_left(_old.id); }
    }
}

// Drop the whole session (companion gone, hub connection lost, back to title).
function mt_net_reset(_reason) {
    var _rt = __mt_rt();
    var _was_online = _rt.online;
    try { mt_monsters_all_mine(); } catch (_em) { mt_tick_error("monsters_back", _em); }
    for (var _i = array_length(_rt.peer_ids) - 1; _i >= 0; _i--) {
        mt_net_remove_peer(_rt.peer_ids[_i]);
    }
    _rt.peers = {};
    _rt.peer_ids = [];
    _rt.online = false;
    _rt.self_id = -1;
    _rt.host_id = -1;
    _rt.look_sent_key = "";
    _rt.state_sent_key = "";
    _rt.pose_sent = undefined;
    // A player waiting in bed is taken out of it by the reset: say so (X42).
    var _night = _rt[$ "night"];
    if (_was_online && _night != undefined && _night.bed) { mt_ui_toast("The connection was lost. Go to bed again to end the day."); }
    mt_money_reset();
    mt_bag_reset();
    mt_progress_reset();
    mt_items_reset();
    mt_world_reset();
    mt_night_reset();
    if (_was_online && _reason != "reconnected") {
        mt_log("session ended: " + string(_reason));
        // A farmhand whose game keeps trying to come back is told what that means.
        var _farm = mt_farm_state();
        if (_farm.was_joined && !_farm.host_left && _rt[$ "menu_mode"] != "off" && _reason != "left the game") {
            mt_ui_toast("Connection lost, trying again. The farm is out of reach until then.");
        } else if (_rt[$ "menu_mode"] != "off" && (!_farm.was_joined || !_farm.host_left)) {
            // Not after stopping it oneself, nor when a popup says it.
            mt_ui_toast(_reason == "companion stopped" ? "The Mistria Together helper stopped: run its installer to play together again." : "Disconnected: " + string(_reason));
        }
    }
}

// Guest: still connected as far as anybody knows, but nothing has come for five
// seconds (the hub says something every two). The connection has probably died:
// what is done to the farm now would be lost, and what is taken from it doubled.
function mt_net_silent() {
    var _rt = __mt_rt();
    return mt_is_guest() && _rt.frame - (_rt[$ "heard_frame"] ?? _rt.frame) > 300;
}

function mt_net_dispatch(_from, _d) {
    if (!is_struct(_d)) { return; }
    var _t = _d[$ "t"];
    if (_from < 0) {
        mt_net_dispatch_system(_t, _d);
        return;
    }
    var _rt = __mt_rt();
    if (!_rt.online) { return; }
    var _peer = mt_peer(_from);
    if (_peer == undefined) { return; }
    // Banned: nothing of it reaches the farm while it is on its way out.
    if (_peer[$ "refused"] == true && _t != "hi") { return; }

    switch (_t) {
        case "ko":  if (_peer.id == _rt.host_id) { mt_farm_sent_away(_d[$ "b"] == 1); } break;
        case "p":   mt_players_on_pose(_peer, _d); break;
        case "ps":  mt_players_on_state(_peer, _d); break;
        case "hi":  mt_players_on_hello(_peer, _d); break;
        default:    mt_world_on_message(_peer, _t, _d); break;
    }
}

function mt_net_dispatch_system(_t, _d) {
    var _rt = __mt_rt();
    switch (_t) {
        case "welcome":
            if (_d.id != _d.host && !mt_farm_may_guest()) {
                // A guest is only ever a farmhand save joined through the title flow.
                mt_log("refusing to join with a save that is not a farmhand save of this farm");
                mt_menu_set("off");
                mt_ui_toast("Your own saves cannot join a farm. Use Multiplayer, then Join, on the title screen.");
                break;
            }
            mt_net_reset("reconnected");
            _rt.online = true;
            _rt.self_id = _d.id;
            _rt.host_id = _d.host;
            var _roster = _d[$ "peers"];
            if (is_array(_roster)) {
                for (var _i = 0; _i < array_length(_roster); _i++) {
                    mt_net_add_peer(_roster[_i].id, string(_roster[_i].name));
                }
            }
            mt_log("online as player " + string(_rt.self_id) + (mt_is_host() ? " (host)" : " (guest)")
                + ", " + string(array_length(_rt.peer_ids)) + " other player(s)");
            if (mt_is_host()) {
                mt_farm_ensure_host_tag();
            }
            mt_players_send_hello(MT_TO_ALL);
            mt_world_on_online();
            break;

        case "join":
            if (!_rt.online) { break; }
            mt_net_add_peer(_d.id, string(_d.name));
            mt_log("player " + string(_d.id) + " joined: " + string(_d.name));
            mt_players_send_hello(_d.id);
            mt_world_on_peer_joined(_d.id);
            break;

        case "leave":
            if (!_rt.online || mt_peer(_d.id) == undefined) { break; }
            mt_net_left(_d.id);
            break;

        case "bye":
            if (is_string(_d[$ "reason"]) && string_pos("host left", _d.reason) > 0) { mt_farm_state().host_left = true; }
            mt_net_reset(is_string(_d[$ "reason"]) ? _d.reason : "connection lost");
            break;

        case "stat":
            var _pings = _d[$ "pings"];
            if (is_array(_pings)) {
                for (var _k = 0; _k < array_length(_pings); _k++) {
                    var _peer = mt_peer(_pings[_k].id);
                    if (_peer != undefined) { _peer.ping = _pings[_k].ms; }
                }
            }
            break;

        case "coming":
            // Part of a world has arrived: on a slow connection asking again
            // would only put another whole world behind it.
            mt_sync_state().coming_frame = _rt.frame;
            break;

        case "blob":
            mt_world_on_blob(_d);
            break;
    }
}

// Housekeeping that has to run even when we are not in the world.
function mt_net_tick() {
    var _rt = __mt_rt();
    var _cfg = mt_config();
    // The engine pauses the whole world when the window loses focus. That is
    // fine alone, but online it would freeze the shared clock for everybody
    // (and makes testing two windows on one machine impossible).
    if (_cfg.no_focus_pause && has_flag(PAUSE_STATUS, PauseStatus.WINDOW)) {
        PAUSE_STATUS = remove_flag(PAUSE_STATUS, PauseStatus.WINDOW);
    }
    mt_net_free_pause();
}

// The game stands paused, but the menu or scene that paused it is not there (one that
// failed while it opened never lets go). Nobody could end that: after a second the mod does.
function mt_net_free_pause() {
    var _rt = __mt_rt();
    var _held = PAUSE_STATUS & (PauseStatus.MENU | PauseStatus.CUTSCENE);
    if (_held != 0 && _rt.online && mt_in_world() && _rt[$ "dev_menu"] != true && ARI.end_of_day_status == undefined && !TAXI.is_traveling()) {
        if (MIST.is_running()) { _held = 0; }
        for (var _i = 0; _i < ANCHOR.open_menus.count(); _i++) { _held = _held & ~ANCHOR.open_menus.get(_i).data.pause; }
    } else { _held = 0; }
    if (_held == 0) { _rt.pause_left = undefined; return; }
    if (_rt[$ "pause_left"] == undefined) { _rt.pause_left = _rt.frame; }
    if (_rt.frame - _rt.pause_left < 60) { return; }
    _rt.pause_left = undefined;
    PAUSE_STATUS = PAUSE_STATUS & ~_held;
    mt_warn("the game stood paused with nothing open (" + string(_held) + "): it goes on");
}
