// Mistria Together - MtNight.gml: the group day end.
// SPDX-License-Identifier: GPL-3.0-or-later
//
// Going to bed means "I am ready", not "start the night". The host keeps the
// ready set; the night starts only when every online player is ready.
//   * Bed (cancellable): the bed interaction is taken over (object.interact).
//     The player waits in a popup; the game's real sleep scene runs only when
//     the host announces the night.
//   * Held (not cancellable): the game's own day-ending path already started
//     (passing out, dying, a day-ending scene), so the player sits at the
//     overnight summary with its "next day" button locked until the night
//     starts.
// Messages: nr {r, held} any -> host; ns {ready, total} host -> all;
// ng {day} host -> all.

function mt_night_state() {
    var _rt = __mt_rt();
    if (_rt[$ "night"] == undefined) { mt_night_reset(); }
    return _rt.night;
}

function mt_night_reset() {
    var _rt = __mt_rt();
    var _old = _rt[$ "night"];
    if (_old != undefined) { mt_night_close_popup(_old); mt_night_unlock(_old); }
    _rt.night = {
        bed: false,         // waiting in bed
        held: false,        // waiting at the overnight summary
        gate_open: false,   // the host announced this night
        popup: undefined,
        popup_text: "",
        no_popup_frames: 0,
        locked: false,      // we locked the summary's button
        morning: undefined, // guest: waiting for the host's morning { applied, frames, popup }
        ready: {},          // host: id -> { held }
        ready_ids: [],      // everyone: last ns
        told: {},           // who this player was told is waiting tonight
        total: 0,
        day: -1,
    };
}

// --- pure logic (unit-testable) ---------------------------------------------

// True when every online player is in the ready list.
function mt_night_all_ready(_online_ids, _ready_ids) {
    if (array_length(_online_ids) == 0) { return false; }
    for (var _i = 0; _i < array_length(_online_ids); _i++) {
        var _found = false;
        for (var _j = 0; _j < array_length(_ready_ids); _j++) {
            if (_ready_ids[_j] == _online_ids[_i]) { _found = true; break; }
        }
        if (!_found) { return false; }
    }
    return true;
}

function mt_night_active() {
    var _rt = __mt_rt();
    return _rt.online && array_length(_rt.peer_ids) > 0;
}

// --- bed takeover ------------------------------------------------------------

// object.interact override: claim only beds, only while playing together.
function mt_night_on_interact(_node) {
    // A bed still ends the day, and the stairs of the house still work.
    if (_node.prototype[$ "bed_kind"] == undefined && _node.prototype[$ "house_stairs"] == undefined && mt_sync_cut_off()) { return true; }
    if (!mt_night_active()) { return mt_items_on_interact(_node); }
    // X28: not before the host's world is in.
    if (mt_sync_holds_player()) { return true; }
    // A building a guest finishes would be lost for the whole farm (X55): the
    // host finishes it, when asked.
    try {
        if (!mt_is_host() && _node.object_id == ObjectId.StableCraftingTable) {
            return mt_progress_guest_build(_node);
        }
    } catch (_e) {}
    var _lock = mt_items_on_interact(_node);
    if (_lock != undefined) { return _lock; }
    try {
        if (_node.prototype[$ "is_journal"] == true && mt_farm_is_farmhand() && is_home_location(CURRENT_LOCATION_ID)) {
            var _diary = mt_menu_escape(popup_creator("misc_local/save_game", "misc_local/save_your_progress"));
            _diary.create_button("misc_local/no");
            _diary.create_button("misc_local/yes", mt_farm_diary_save);
            _diary.spawn();
            return true;
        }
        if (_node.prototype.bed_kind == undefined) { return undefined; }
        if (!is_home_location(CURRENT_LOCATION_ID) || !requirements_pass(Requirement.Sleep)) { return undefined; }
        var _n = mt_night_state();
        if (_n.bed || _n.held) { return true; }
        var _popup = mt_menu_escape(popup_creator("misc_local/bed", "misc_local/go_to_sleep"));
        _popup.create_button("misc_local/cancel");
        _popup.create_button("misc_local/sleep", mt_night_go_bed, [_node]);
        _popup.spawn();
        return true;
    } catch (_e) {
        mmapi_warn_rate_limited("mt_night_interact", MT_MOD, "bed takeover failed: " + string(_e));
        return undefined;
    }
}

// The player said "sleep": record the bed as the game does, then wait.
function mt_night_go_bed(_node) {
    var _n = mt_night_state();
    if (TAXI.is_traveling() || _n.bed || _n.held) { return; }
    if (CLOCK.time >= hours(25) + minutes(50)) { T2R.write("slept_last_minute", true); }
    if (_node != undefined) {
        ARI.last_bed_used = {
            location_id: CURRENT_LOCATION_ID,
            ni: GRID.node_index_for_cell(_node.top_left_x, _node.top_left_y),
        };
    }
    var _spouse = undefined;
    with (par_NPC) {
        if (!self.me.is_spouse()) { continue; }
        _spouse = npc_id_to_string(self.npc_id);
        break;
    }
    MIST.blackboard.insert("spouse", _spouse);
    MIST.blackboard.insert("spouse_is_present", _spouse != undefined);
    if (!mt_night_active()) {
        // Alone: the game's own bed, exactly as without the mod.
        MIST.request_scene("sleep");
        return;
    }
    try { mt_bed_lie_down(_node); } catch (_el) { mmapi_warn_rate_limited("mt_bed_lie", MT_MOD, "could not lie down: " + string(_el)); }
    _n.bed = true;
    mt_night_report(1, 0);
    // For a host who is the last one, that report has just started the night.
    if (_n.bed) { mt_night_show_popup(); }
}

function mt_night_get_up(_unused = 0) {
    var _n = mt_night_state();
    if (!_n.bed) { return; }
    _n.bed = false;
    mt_night_close_popup(_n);
    mt_night_report(0, 0);
}

// Names are drawn in the corner by the HUD (MtUi.gml); the popup only counts,
// so that its text keeps about the same length.
function mt_night_status_text() {
    var _total = array_length(__mt_rt().peer_ids) + 1;
    var _ready = array_length(mt_night_state().ready_ids);
    return "Waiting for everyone: " + string(_ready) + " of " + string(_total)
        + " ready. Who is ready is shown in the top-left corner.";
}

function mt_night_show_popup() {
    var _n = mt_night_state();
    var _text = mt_night_status_text();
    // Already on screen: change its text in place. Rebuilding the popup would
    // reset its focus.
    if (_n.popup != undefined) {
        if (_n.popup_text != _text) {
            try {
                _n.popup.body_text.set_text(_text);
                _n.popup_text = _text;
            } catch (_e) {
                mmapi_warn_rate_limited("mt_night_text", MT_MOD, "could not update the waiting popup: " + string(_e));
            }
        }
        return;
    }
    _n.popup_text = _text;
    var _popup = mt_menu_escape(popup_creator(mt_menu_text("In bed"), mt_menu_text(_n.popup_text)));
    _popup.create_button(mt_menu_text("Get up"), mt_night_get_up);
    // Low on the screen: whoever lies in the bed is in its middle.
    _popup.backplate.set_y(68);
    _popup.spawn();
    _n.popup = _popup;
    _n.no_popup_frames = 0;
}

function mt_night_close_popup(_n) {
    if (_n.popup == undefined) { return; }
    try { _n.popup.close(); } catch (_e) {}
    _n.popup = undefined;
}

// --- reporting ----------------------------------------------------------------

function mt_night_report(_ready, _held) {
    var _rt = __mt_rt();
    if (mt_is_host()) {
        mt_night_host_set(_rt.self_id, _ready == 1, _held);
    } else {
        mt_send(MT_TO_HOST, { t: "nr", r: _ready, held: _held, d: CALENDAR.time });
    }
}

// --- host: the ready set --------------------------------------------------------

// The shares of an announced night, for a player that came back under a new id:
// the share of an id that is no longer online becomes its own (X22).
function mt_night_share_for(_shares, _id) {
    var _rt = __mt_rt();
    var _out = {};
    var _names = struct_get_names(_shares);
    var _orphan = undefined;
    for (var _i = 0; _i < array_length(_names); _i++) {
        var _k = _names[_i];
        _out[$ _k] = _shares[$ _k];
        var _known = (_k == string(_rt.self_id) || _k == string(_id));
        for (var _p = 0; _p < array_length(_rt.peer_ids); _p++) { if (_k == string(_rt.peer_ids[_p])) { _known = true; } }
        if (!_known && _orphan == undefined) { _orphan = _k; }
    }
    if (_out[$ string(_id)] == undefined && _orphan != undefined) {
        _out[$ string(_id)] = _out[$ _orphan];
        struct_remove(_out, _orphan);
    }
    return _out;
}

// Host: a farmhand held at the summary of a day that is over here (it dropped
// out during that night and came back after it). Nobody would announce that
// night again: let it go. Its share was settled when it said hello.
function mt_night_release_late(_id, _d) {
    if (_d[$ "held"] != 1 || !is_numeric(_d[$ "d"]) || _d.d >= CALENDAR.time || mt_night_state().gate_open) { return false; }
    mt_log("night: player " + string(_id) + " is still at the summary of an earlier day, letting it go");
    mt_send(_id, { t: "ng", day: _d.d, bin: 0, shares: {}, late: 1 });
    return true;
}

function mt_night_host_set(_id, _on, _held) {
    var _n = mt_night_state();
    var _key = string(_id);
    if (_on) { _n.ready[$ _key] = { held: _held == 1 }; }
    else if (_n.ready[$ _key] != undefined) { struct_remove(_n.ready, _key); }
    // A player that is held at its summary for a night already announced (it
    // dropped and came back) is let go with the same announcement (X39).
    if (_on && _held == 1 && _n.gate_open && _n[$ "ng"] != undefined && _id != __mt_rt().self_id) {
        mt_log("night: sending the announcement again to " + string(_id));
        // It pays itself after all.
        struct_remove(mt_money_state().peer_late, string(_id));
        mt_send(_id, { t: "ng", day: _n.ng.day, bin: _n.ng.bin, shares: mt_night_share_for(_n.ng.shares, _id) });
    }
    mt_night_host_check();
}

// Somebody went to bed (or was knocked out) while this player is still up: say
// so once a night, they cannot go on alone.
function mt_night_tell_waiting(_n, _ready) {
    var _me = __mt_rt().self_id;
    for (var _i = 0; _i < array_length(_ready); _i++) {
        var _key = string(_ready[_i]);
        if (_ready[_i] == _me || _n.told[$ _key] != undefined) { continue; }
        _n.told[$ _key] = true;
        if (!_n.bed && !_n.held && !_n.gate_open) {
            mt_ui_toast(mt_peer_name(_ready[_i]) + " is done for today. Go to bed when you are ready.");
        }
    }
}

function mt_night_host_check() {
    var _rt = __mt_rt();
    var _n = mt_night_state();
    if (!mt_is_host()) { return; }
    var _online = [_rt.self_id];
    for (var _i = 0; _i < array_length(_rt.peer_ids); _i++) { array_push(_online, _rt.peer_ids[_i]); }
    var _ready = [];
    for (var _k = 0; _k < array_length(_online); _k++) {
        if (_n.ready[$ string(_online[_k])] != undefined) { array_push(_ready, _online[_k]); }
    }
    var _all = !_n.gate_open && array_length(_online) > 1 && mt_night_all_ready(_online, _ready);
    if (!_all) {
        mt_night_tell_waiting(_n, _ready);
        _n.ready_ids = _ready;
        mt_send(MT_TO_ALL, { t: "ns", ready: _ready, total: array_length(_online) });
        if (_n.bed && _n.popup != undefined) { mt_night_show_popup(); }
        return;
    }
    // Everyone is ready: the night starts.
    var _w = mt_world_state();
    _w.st_night = true;
    _w.time_sent_frame = -100000;
    _n.day = CALENDAR.time;
    mt_log("night starts, " + string(array_length(_online)) + " player(s) ready");
    // A host whose day ended first (it fainted) has sold already: its summary
    // empties the bin, and the payment was held back until now.
    var _held = mt_money_state();
    var _bin = _held.cancelled ? _held.local_bin : mt_money_bin_total();
    var _shares = mt_money_state().mode == "shared" ? mt_money_split(_bin, [_rt.self_id], _rt.self_id) : mt_money_split(_bin, _online, _rt.self_id);
    _n.ng = { day: _n.day, bin: _bin, shares: _shares };
    mt_send(MT_TO_ALL, { t: "ng", day: _n.day, bin: _bin, shares: _shares });
    mt_money_on_night(_n.day, _bin, _shares);
    mt_night_run();
}

function mt_night_on_message(_peer, _t, _d) {
    var _rt = __mt_rt();
    var _n = mt_night_state();
    switch (_t) {
        case "nr":
            if (mt_is_host()) { 
                if (mt_night_release_late(_peer.id, _d)) { break; }
                mt_night_host_set(_peer.id, _d[$ "r"] == 1, _d[$ "held"]);
            }
            break;
        case "ns":
            if (_peer.id != _rt.host_id) { break; }
            mt_night_tell_waiting(_n, is_array(_d[$ "ready"]) ? _d.ready : []);
            _n.ready_ids = is_array(_d[$ "ready"]) ? _d.ready : [];
            if (_n.bed && _n.popup != undefined) { mt_night_show_popup(); }
            break;
        case "ng":
            if (_peer.id != _rt.host_id) { break; }
            _n.day = _d[$ "day"];
            mt_log("night: announced for day " + string(_n.day) + ", share " + string(is_struct(_d[$ "shares"]) ? (_d.shares[$ string(_rt.self_id)] ?? -1) : -2));
            // A late release says nothing about money: a share announced before stays.
            if (_d[$ "late"] != 1 || mt_money_state().plan == undefined) {
                mt_money_on_night(_n.day, _d[$ "bin"] ?? 0, _d[$ "shares"]);
            }
            mt_world_state().st_night = true;
            mt_night_run();
            break;
    }
}

// The night is on: bed players run the game's sleep scene, held players are let go.
function mt_night_run() {
    var _n = mt_night_state();
    var _was_held = _n.held;
    _n.gate_open = true;
    mt_night_close_popup(_n);
    mt_night_unlock(_n);
    if (_n.bed) {
        _n.bed = false;
        // Lying there already: no walk to the bed. With a spouse from the town the
        // game's own scene, in which the two kiss.
        var _lies = __mt_rt()[$ "lying"] != undefined && !ARI.has_spouse();
        try {
            if (_lies) { TANGO.play("Music/Jingles/GoToSleep"); }
            MIST.request_scene(_lies ? "mt_sleep" : "sleep");
            if (_lies) { obj_ari.set_animation(AnimationName.SleepLoop); }
        }
        catch (_e) { mmapi_warn_rate_limited("mt_night_scene", MT_MOD, "could not start the sleep scene: " + string(_e)); }
    } else if (!_was_held) {
        // Neither in bed nor held (for example got up just as the night began):
        // the night still ends for this player.
        try { mt_night_end_day(EndOfDayStatus.Normal); }
        catch (_e2) { mmapi_warn_rate_limited("mt_night_pass", MT_MOD, "could not end the day: " + string(_e2)); }
    }
}

// End this player's day where they stand. The status first, as the game's own
// fainting does (obj_ari should_faint): without it the game sees 2:00 on the
// clock once the night is on and ends the same day a second time.
function mt_night_end_day(_status) {
    if (ARI.end_of_day_status != undefined) { return; }     // already ending
    ARI.end_of_day_status = _status;
    pass_out(_status == EndOfDayStatus.Fainted);
}

// Two seconds after waking up (also after joining) the game clears the status. A
// day that ended within those two seconds loses it, the game sees 2:00 on the
// clock and ends the day again: the second summary takes the player out of the
// bed while it wakes up, which stops the game with an error.
function mt_night_keep_status() {
    var _n = mt_night_state();
    if (ANCHOR.get_menu(Menu.Eod) == undefined) { _n.ending = undefined; return; }
    var _e = _n[$ "ending"];
    if (ARI.end_of_day_status != undefined) {
        if (_e == undefined) { _n.ending = { status: ARI.end_of_day_status, day: CALENDAR.time }; }
    } else if (_e != undefined && _e.day == CALENDAR.time) {
        ARI.end_of_day_status = _e.status;
    }
}

// --- held at the summary ----------------------------------------------------------

function mt_night_unlock(_n) {
    if (!_n.locked) { return; }
    _n.locked = false;
    try {
        var _eod = ANCHOR.get_menu(Menu.Eod);
        if (_eod != undefined && _eod[$ "next_day_button"] != undefined) { _eod.next_day_button.unlock(); }
    } catch (_e) {}
}

// Per frame, while online with others.
function mt_night_tick() {
    try { mt_night_keep_status(); } catch (_ek) { mt_tick_error("night_status", _ek); }
    var _n = mt_night_state();
    if (!mt_night_active()) {
        if (_n.locked) { mt_night_unlock(_n); }
        _n.held = false;
        if (_n.bed) { _n.bed = false; mt_night_close_popup(_n); }
        return;
    }
    // The waiting popup was dismissed some other way: that means "get up".
    if (_n.bed && _n.popup != undefined) {
        if (ANCHOR.get_menu(Menu.Popup) == undefined) {
            _n.no_popup_frames += 1;
            if (_n.no_popup_frames > 10) { _n.popup = undefined; mt_night_get_up(); }
        } else { _n.no_popup_frames = 0; }
    }
    // On its own: a failure here must not stop the end-of-day hold below.
    try { mt_night_tick_morning(); } catch (_e) { mt_tick_error("morning", _e); }
    var _eod = ANCHOR.get_menu(Menu.Eod);
    if (_eod == undefined) { return; }
    if (_n.gate_open) { return; }
    // The day is ending for this player without the group: hold them here.
    if (!_n.held) {
        _n.held = true;
        if (_n.bed) { _n.bed = false; mt_night_close_popup(_n); }
        mt_night_report(1, 1);
    }
    var _btn = _eod[$ "next_day_button"];
    if (_btn != undefined && _btn.is_unlocked()) {
        _btn.lock();
        _n.locked = true;
    }
}

// --- events -------------------------------------------------------------------------

function mt_night_on_new_day(_ctx) {
    var _rt = __mt_rt();
    mt_bed_on_new_day();
    if (!_rt.online) { return; }
    mt_items_on_new_day();
    var _n = mt_night_state();
    var _was_night = _n.gate_open;
    if (!_n.gate_open && array_length(_rt.peer_ids) > 0) {
        mt_warn("the day ended without the group's night; falling back to the host's world");
    }
    if (!mt_is_host() && _was_night && array_length(_rt.peer_ids) > 0) { mt_night_wait_morning(); }
    mt_night_close_popup(_n);
    _n.bed = false;
    _n.held = false;
    _n.gate_open = false;
    _n.ng = undefined;
    _n.locked = false;
    _n.ready = {};
    _n.ready_ids = [];
    _n.told = {};
    if (mt_is_host()) { mt_send(MT_TO_ALL, { t: "ns", ready: [], total: array_length(_rt.peer_ids) + 1 }); }
}

// A guest's own night is over; its morning is the host's. Wait for it.
function mt_night_morning_popup() {
    var _popup = undefined;
    try {
        _popup = mt_menu_escape(popup_creator(mt_menu_text("Good morning"), mt_menu_text("Waiting for the host's morning...")));
        _popup.create_button(mt_menu_text("OK"));
        _popup.spawn();
    } catch (_e) { _popup = undefined; }
    return _popup;
}

function mt_night_wait_morning() {
    var _n = mt_night_state();
    // The popup opens after three seconds without a scene: a scene that starts on
    // waking (a wedding, a birth) must not have it on top (TODO 1g).
    _n.morning = { applied: mt_sync_state().applied, frames: 0, popup: undefined, opened: false, had_scene: false, reopens: 0, gone: 0 };
}

function mt_night_tick_morning() {
    var _n = mt_night_state();
    var _m = _n.morning;
    if (_m == undefined) { return; }
    _m.frames += 1;
    if (mt_sync_state().applied > _m.applied || !__mt_rt().online) {
        try { if (_m.popup != undefined) { _m.popup.close(); } } catch (_e) {}
        _n.morning = undefined;
    } else if (MIST.is_running() || has_flag(PAUSE_STATUS, PauseStatus.CUTSCENE)) {
        // A scene that starts on waking (a wedding, a birth) plays first: no
        // popup over it. The snapshot waits for its end (TODO 1g).
        try {
            if (_m.popup != undefined && ANCHOR.get_menu(Menu.Popup) == _m.popup) { _m.popup.close(); }
        } catch (_e2) {}
        _m.popup = undefined;
        _m.had_scene = true;
        _m.gone = 0;
        _m.frames = 0;
    } else if (!_m.opened) {
        // After a morning scene the player is already in their day: no popup.
        if (_m.had_scene) { _m.opened = true; }
        else if (_m.frames > 180) { _m.opened = true; _m.popup = mt_night_morning_popup(); }
    } else if (_m.had_scene) {
        // Waiting quietly for the snapshot (it applies once the scene is
        // over); ask again if it does not come.
        if (_m.frames > 900) {
            _m.frames = 0;
            var _s2 = mt_sync_state();
            _s2.want_snapshot = true;
            _s2.requested_frame = -100000;
        }
    } else if (_m.reopens < 3 && ANCHOR.get_menu(Menu.Popup) == undefined) {
        // The player dismissed the popup before the host's morning arrived: the
        // guest must not act in its own simulated morning, so show it again (at
        // most three times, so it can never trap anybody).
        _m.gone += 1;
        if (_m.gone > 20) {
            _m.gone = 0;
            _m.reopens += 1;
            _m.popup = mt_night_morning_popup();
        }
    } else if (_m.frames > 900) {
        // Still no morning from the host: keep waiting, and ask again.
        _m.frames = 0;
        var _s = mt_sync_state();
        _s.want_snapshot = true;
        _s.requested_frame = -100000;
    }
}

// A player left: they no longer count, and the night may start without them.
function mt_night_on_leave(_id) {
    var _n = mt_night_state();
    if (mt_is_host()) {
        if (_n.ready[$ string(_id)] != undefined) { struct_remove(_n.ready, string(_id)); }
        mt_night_host_check();
    }
    if (array_length(__mt_rt().peer_ids) == 0) {
        // The waiting popup closes with the group: say why.
        if (_n.bed) {
            mt_log("everyone else left while waiting in bed");
            mt_ui_toast("Everyone else left. Go to bed again to end the day.");
        }
        // An announced night stays announced until this game's own new day:
        // forgetting it would let the same night start twice, the second
        // time with an empty bin (X22).
        var _open = _n.gate_open;
        var _day = _n.day;
        var _ng = _n[$ "ng"];
        mt_night_reset();
        if (_open) {
            var _n2 = mt_night_state();
            _n2.gate_open = true;
            _n2.day = _day;
            _n2.ng = _ng;
        }
    }
}

function mt_night_dev_state() {
    var _n = mt_night_state();
    var _eod = ANCHOR.get_menu(Menu.Eod);
    var _btn = _eod == undefined ? undefined : _eod[$ "next_day_button"];
    return {
        bed: _n.bed, held: _n.held, gate_open: _n.gate_open, ready: _n.ready_ids,
        popup_text: _n.popup != undefined ? _n.popup.body_text.get_text() : "",
        morning: _n.morning != undefined,
        eod: _eod != undefined,
        eod_button: _btn != undefined,
        eod_locked: _btn != undefined ? !_btn.is_unlocked() : false,
        // Why a summary does not move on after its button was pressed (the game
        // locks it and plays the renown, naming and calendar sequences).
        eod_renown: ANCHOR.get_menu(Menu.RenownSequence) != undefined,
        eod_popup: ANCHOR.get_menu(Menu.Popup) != undefined,
        eod_popup_text: mt_night_dev_popup_text(),
        eod_scene: MIST.is_running(),
    };
}

function mt_night_dev_popup_text() {
    try {
        var _p = ANCHOR.get_menu(Menu.Popup);
        if (_p == undefined) { return ""; }
        var _t = _p[$ "title_text"] != undefined ? _p.title_text.get_text() : "";
        var _b = _p[$ "body_text"] != undefined ? _p.body_text.get_text() : "";
        return string(_t) + " | " + string(_b);
    } catch (_e) { return "?" + string(_e); }
}
