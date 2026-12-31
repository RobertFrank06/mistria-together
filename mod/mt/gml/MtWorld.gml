// Mistria Together - MtWorld.gml: the session clock, calendar and weather.
// SPDX-License-Identifier: GPL-3.0-or-later
//
// There is one session time `st` (game seconds of the day). The host advances
// it every frame unless the host paused the session; guests receive it and
// extrapolate between messages. Every machine keeps its own CLOCK.time close
// to `st`, but only while its own game is not paused, so a menu, shop or
// scene freezes only that player's game and it catches up afterwards. Only while
// every player's game is paused does `st` stand still (mt_world_all_paused). Time
// skips of scenes and oversleeping are ignored while others are online, those of
// a recipe move `st` for everyone: CLOCK.jump is wrapped (mt_clock_jump).

#macro MT_TIME_INTERVAL 30
// A local clock this far behind `st` (game seconds) catches up with a jump
// (which also moves townspeople); closer than that it is simply set.
#macro MT_TIME_SET_LIMIT 120
#macro MT_DAY_END hours(26)

function mt_world_state() {
    var _rt = __mt_rt();
    if (_rt.world == undefined) { mt_world_reset(); }
    return _rt.world;
}

function mt_world_reset() {
    var _rt = __mt_rt();
    var _old = _rt.world;
    // Give a guest back its own day length.
    if (_old != undefined && _old[$ "own_mpd"] != undefined) { MINUTES_PER_DAY = _old.own_mpd; }
    if (_old != undefined && _old[$ "own_fbt"] != undefined) { try { SETTINGS.set("can_burn_fruit_trees", _old.own_fbt); } catch (_ef) {} }
    try { mt_mines_keep(_old); } catch (_ek) {}
    _rt.world = {
        time_sent_frame: -100000,
        time_sent_key: "",
        have_time: false,       // guest: at least one time message arrived
        st: 0,                  // session time, game seconds of the day
        st_active: false,       // host: st is being driven (a guest is online)
        st_night: false,        // host: a night is running (Phase 2)
        still: false,           // every player has a menu open: `st` stands still
        mine_itin: undefined,   // the day's dungeon rooms, chosen by the host
        mines: false,           // shared mine floors (the host's setting)
        mine_seed: 1,           // session seed for floor generation
        own_mpd: undefined,     // guest: its own MINUTES_PER_DAY while following the host's
        own_fbt: undefined,     // guest: its own "can burn fruit trees" while following the host's
    };
    mt_sync_reset();
}

function mt_world_on_online() {
    // A host that had shared mines switched on gets them back with the session.
    if (mt_is_host() && mt_farm_state()[$ "mines_pref"] != false) { mt_mines_host_set(true); }
    mt_sync_on_online();
}

function mt_world_on_peer_joined(_id) {
    var _w = mt_world_state();
    _w.time_sent_frame = -100000;    // push the time to the newcomer right away
    mt_progress_send_all(_id);
    mt_progress_state().taken_sent = "";   // the newcomer learns who is engaged or married
    if (mt_is_host() && _w.mines && _w.mine_itin == undefined) { mt_mines_host_make(); }
    if (mt_is_host() && _w.mine_itin != undefined) { mt_send(_id, mt_mines_day_message()); }
    // Who is already in bed (the newcomer is not, so this starts no night).
    if (mt_is_host() && !mt_night_state().gate_open) { mt_night_host_check(); }
}

// True while the session clock is in charge of this machine's clock.
function mt_world_clock_driven() {
    var _rt = __mt_rt();
    if (!_rt.online) { return false; }
    var _w = mt_world_state();
    return mt_is_host() ? _w.st_active : _w.have_time;
}

function mt_world_time_message() {
    var _w = mt_world_state();
    return {
        t: "tm",
        cal: CALENDAR.time,
        clk: CLOCK.time,
        st: floor(_w.st),
        night: _w.st_night ? 1 : 0,
        hs: _w.still ? 1 : undefined,
        mpd: MINUTES_PER_DAY,
        mn: _w.mines ? 1 : 0,
        ms: _w.mine_seed,
        w: WEATHER.weather,
        fc: WEATHER.forecast,
        us: WEATHER.under_spell == true ? 1 : 0,
        fb: SETTINGS.get("can_burn_fruit_trees") == false ? 0 : 1,
    };
}

// Host: is nobody playing right now, each with a menu, a shop or a scene open? Who waits
// at the overnight summary does not count, unless all of them do.
function mt_world_all_paused() {
    var _rt = __mt_rt();
    var _ready = mt_night_state().ready;
    var _held = 0;
    if (mt_night_state().held) { _held += 1; }
    else if (!mt_in_world() || !game_paused()) { return false; }
    for (var _i = 0; _i < array_length(_rt.peer_ids); _i++) {
        var _id = _rt.peer_ids[_i];
        if (_ready[$ string(_id)] != undefined && _ready[$ string(_id)].held) { _held += 1; continue; }
        var _p = mt_peer(_id);
        if (_p == undefined || _p.state[$ "pz"] != 1) { return false; }
    }
    return _held <= array_length(_rt.peer_ids);
}

// Wrap CLOCK.jump once per Clock (a new one is built every morning).
function mt_world_wrap_clock() {
    if (CLOCK == undefined || CLOCK[$ "__mt_jump"] != undefined) { return; }
    CLOCK.__mt_jump = CLOCK.jump;
    CLOCK.jump = method(CLOCK, mt_clock_jump);
}

// What the game (recipes, scenes, oversleeping) calls instead of the real jump.
function mt_clock_jump(_time) {
    if (mt_world_clock_driven() && !__mt_rt().jump_allowed) {
        // Neither a scene nor waking up late: something that takes its time was made.
        if (MIST.active_cutscene == undefined && ARI.end_of_day_status == undefined && _time > CLOCK.time) {
            mt_world_craft_time(_time - CLOCK.time);
            mt_clock_jump_real(_time);
            return;
        }
        mmapi_log_debug(MT_MOD, "ignored a time skip to " + string(_time) + " while playing together");
        return;
    }
    mt_clock_jump_real(_time);
}

// A recipe took `_took` game seconds: they pass for everyone, but never past midnight,
// as alone, where nothing can be made that would take longer.
function mt_world_craft_time(_took) {
    var _w = mt_world_state();
    _w.st = max(_w.st, min(hours(24), _w.st + _took));
    if (mt_is_host()) { _w.time_sent_frame = -100000; }
    else { mt_send(MT_TO_HOST, { t: "tj", d: _took }); }
}

// The game's own jump, used by the mod to catch a clock up.
function mt_clock_jump_real(_time) {
    var _rt = __mt_rt();
    _rt.jump_allowed = true;
    try {
        if (CLOCK[$ "__mt_jump"] != undefined) { CLOCK.__mt_jump(_time); } else { CLOCK.jump(_time); }
    } catch (_e) {
        mmapi_warn_rate_limited("mt_jump", MT_MOD, "clock jump failed: " + string(_e));
    }
    _rt.jump_allowed = false;
}

// Keep the local clock near session time unless this game is paused.
function mt_world_follow() {
    var _w = mt_world_state();
    if (!mt_world_clock_driven() || game_paused() || _w.st_night) { return; }
    var _target = min(MT_DAY_END, floor(_w.st));
    var _diff = _target - CLOCK.time;
    if (_diff <= 0) { return; }
    if (_diff <= MT_TIME_SET_LIMIT) { CLOCK.time = int64(_target); }
    else { mt_clock_jump_real(_target); }
}

function mt_world_tick() {
    // The clock part on its own: if it throws every frame, money, mines,
    // progress, items and sync below must still run (V14).
    try { mt_world_tick_clock(); } catch (_e) { mt_tick_error("clock", _e); }
    try { mt_money_tick(); } catch (_e) { mt_tick_error("money", _e); }
    try { mt_mines_tick(); } catch (_e) { mt_tick_error("mines", _e); }
    try { mt_story_tick(); } catch (_e) { mt_tick_error("story", _e); }
    try { mt_progress_tick(); } catch (_e) { mt_tick_error("progress", _e); }
    try { if (mt_night_active() && mt_in_world()) { mt_herd_tick(); } } catch (_e) { mt_tick_error("herd", _e); }
    try { mt_items_tick(); } catch (_e) { mt_tick_error("items", _e); }
    try { mt_sync_tick(); } catch (_e) { mt_tick_error("sync", _e); }
    // After the chests: what went into one is told before the bag lacks it.
    try { mt_bag_tick(); } catch (_e) { mt_tick_error("bag", _e); }
}

function mt_world_tick_clock() {
    mt_dev_check_tick("clock");
    var _rt = __mt_rt();
    var _w = mt_world_state();
    if (CLOCK != undefined) { mt_world_wrap_clock(); }
    if (CLOCK != undefined && WEATHER != undefined) {
        if (mt_is_host()) {
            if (array_length(_rt.peer_ids) > 0) {
                if (!_w.st_active) { _w.st = CLOCK.time; _w.st_active = true; }
                _w.still = mt_world_all_paused();
                if (!_w.st_night && !_w.still) { _w.st = min(MT_DAY_END, _w.st + GAME_SECONDS_PER_FRAME); }
            } else {
                _w.still = false;
                _w.st = CLOCK.time;
                _w.st_active = false;
            }
            var _key = string(_w.still) + string(_w.st_night) + string(MINUTES_PER_DAY) + string(_w.mines);
            if (_key != _w.time_sent_key) { _w.time_sent_key = _key; _w.time_sent_frame = -100000; }
            if (_rt.frame - _w.time_sent_frame >= MT_TIME_INTERVAL) {
                _w.time_sent_frame = _rt.frame;
                if (array_length(_rt.peer_ids) > 0) { mt_send(MT_TO_ALL, mt_world_time_message()); }
            }
        } else if (_w.have_time && !_w.st_night && !_w.still) {
            _w.st = min(MT_DAY_END, _w.st + GAME_SECONDS_PER_FRAME);
        }
        mt_world_follow();
    }
}

// The host waits at its overnight summary: the world tick does not run, but the
// session clock must keep moving, or guests would stay pinned to a frozen time
// and a player who joins now would get no clock at all. Same rule as the world
// tick: advance unless in the night.
function mt_world_tick_summary() {
    var _rt = __mt_rt();
    var _w = mt_world_state();
    if (!_w.st_active || _w.st_night) { return; }
    _w.still = mt_world_all_paused();
    if (!_w.still) { _w.st = min(MT_DAY_END, _w.st + GAME_SECONDS_PER_FRAME); }
    if (_rt.frame % MT_TIME_INTERVAL != 0) { return; }
    try { mt_send(MT_TO_ALL, mt_world_time_message()); }
    catch (_et) { mmapi_warn_rate_limited("mt_time_summary", MT_MOD, "could not send the clock at the summary: " + string(_et)); }
}

function mt_world_on_time(_peer, _d) {
    var _rt = __mt_rt();
    if (_peer.id != _rt.host_id) { return; }
    if (CLOCK == undefined || CALENDAR == undefined) { return; }
    var _w = mt_world_state();
    _w.st_night = _d[$ "night"] == 1;
    _w.still = _d[$ "hs"] == 1;
    _w.mines = _d[$ "mn"] == 1;
    if (is_numeric(_d[$ "ms"])) { _w.mine_seed = _d.ms; }
    // Fire on fruit trees follows the host's setting: the trees are the farm's
    // (DESIGN section 3). A guest takes the host's value while in the session.
    if (is_numeric(_d[$ "fb"])) {
        try {
            if (_w.own_fbt == undefined) { _w.own_fbt = SETTINGS.get("can_burn_fruit_trees") != false; }
            var _fbv = _d.fb == 1;
            if (SETTINGS.get("can_burn_fruit_trees") != _fbv) { SETTINGS.set("can_burn_fruit_trees", _fbv); }
        } catch (_efb) { mmapi_warn_rate_limited("mt_fruit_burn", MT_MOD, "could not follow the host's fire setting: " + string(_efb)); }
    }

    if (is_numeric(_d[$ "mpd"]) && _d.mpd > 0 && _d.mpd != MINUTES_PER_DAY) {
        if (_w.own_mpd == undefined) { _w.own_mpd = MINUTES_PER_DAY; }
        MINUTES_PER_DAY = _d.mpd;
    }

    if (is_numeric(_d[$ "cal"]) && _d.cal != CALENDAR.time) {
        mt_sync_on_host_day(_d.cal);
    }
    var _st = is_numeric(_d[$ "st"]) ? _d.st : _d[$ "clk"];
    if (is_numeric(_st)) {
        _w.st = _st;
        if (!_w.have_time) {
            // First contact: start from the host's time, even if that is earlier.
            CLOCK.time = int64(_st);
        }
        _w.have_time = true;
    }
    if (WEATHER != undefined) {
        try {
            if (is_array(_d[$ "fc"])) { WEATHER.forecast = _d.fc; }
            // A farmhand's own Summon Rain lasts until it leaves the room, as alone.
            if (_d[$ "w"] != undefined && _d.w != WEATHER.weather && WEATHER.under_spell != true) {
                if (_d[$ "us"] == 1) {
                    // The host's Summon Rain waters where the host stands only;
                    // do not let set_weather water this farm too (X48).
                    WEATHER.weather = _d.w;
                    WEATHER.set_atmosphere(weather_to_atmosphere(_d.w, CALENDAR.time));
                } else { WEATHER.set_weather(_d.w); }
            }
        } catch (_e2) {
            mmapi_warn_rate_limited("mt_weather", MT_MOD, "weather sync failed: " + string(_e2));
        }
    }
}

function mt_world_on_message(_peer, _t, _d) {
    if (_t == "tm") {
        mt_world_on_time(_peer, _d);
        return;
    }
    if (_t == "tj") {
        // Not one that arrives when the day is over.
        if (mt_is_host() && is_numeric(_d[$ "d"]) && _d.d > 0 && mt_world_state().st_active && !mt_world_state().st_night) { mt_world_craft_time(_d.d); }
        return;
    }
    if (_t == "st" || _t == "sr" || _t == "qs" || _t == "qa" || _t == "rb" || _t == "sf" || _t == "vs" || _t == "va" || _t == "se") {
        try { mt_story_on_message(_peer, _t, _d); } catch (_est) { mmapi_warn_rate_limited("mt_story_msg", MT_MOD, "could not apply " + _t + ": " + string(_est)); }
        return;
    }
    if (_t == "cq" || _t == "cp") {
        try { mt_couple_on_message(_peer, _t, _d); } catch (_ecq) { mmapi_warn_rate_limited("mt_couple_msg", MT_MOD, "could not apply " + _t + ": " + string(_ecq)); }
        return;
    }
    if (_t == "mv" || _t == "mo" || _t == "mh") {
        try { mt_monsters_on_message(_peer, _t, _d); } catch (_emo) { mmapi_warn_rate_limited("mt_monsters_msg", MT_MOD, "could not apply " + _t + ": " + string(_emo)); }
        return;
    }
    if (_t == "mi" || _t == "mq" || _t == "mr" || _t == "mk") {
        mt_mines_on_message(_peer, _t, _d);
        return;
    }
    if (_t == "id" || _t == "ic" || _t == "cg" || _t == "cd" || _t == "ix" || _t == "il" || _t == "kl" || _t == "kg" || _t == "kd" || _t == "kr" || _t == "tq" || _t == "tg") {
        mt_items_on_message(_peer, _t, _d);
        return;
    }
    if (_t == "mu" || _t == "md" || _t == "an" || _t == "wu" || _t == "wg" || _t == "bq" || _t == "bn" || _t == "dc" || _t == "ft" || _t == "rg" || _t == "rt" || _t == "ra" || _t == "pk" || _t == "ms" || _t == "ch" || _t == "pp") {
        mt_progress_on_message(_peer, _t, _d);
        return;
    }
    if (_t == "bg") {
        try { mt_bag_on_message(_peer, _d); } catch (_ebg) { mmapi_warn_rate_limited("mt_bag_msg", MT_MOD, "could not take a bag: " + string(_ebg)); }
        return;
    }
    if (_t == "am") {
        try { mt_herd_on_message(_peer, _d); } catch (_eam) { mmapi_warn_rate_limited("mt_herd_msg", MT_MOD, "could not move the animals: " + string(_eam)); }
        return;
    }
    if (_t == "aa" || _t == "ar" || _t == "ax" || _t == "de" || _t == "tf" || _t == "hu") {
        mt_ranch_on_message(_peer, _t, _d);
        return;
    }
    if (_t == "gd" || _t == "gx" || _t == "gb" || _t == "gm" || _t == "gr") {
        mt_money_on_message(_peer, _t, _d);
        return;
    }
    if (_t == "nr" || _t == "ns" || _t == "ng") {
        mt_night_on_message(_peer, _t, _d);
        return;
    }
    mt_sync_on_message(_peer, _t, _d);
}

function mt_world_on_blob(_d) {
    mt_sync_on_blob(_d);
}

// clock.time_advance filter: while the session clock drives this machine its
// own clock never self-advances (mt_world_follow moves it instead).
function mt_world_filter_time_advance(_value, _ctx) {
    if (_value == undefined) { return undefined; }
    return mt_world_clock_driven() ? 0 : undefined;
}

function mt_world_on_new_day(_ctx) {
    mt_progress_perks_release();
    try { mt_progress_ranch_morning(); }
    catch (_er) { mmapi_warn_rate_limited("mt_ranch_morning", MT_MOD, "ranching overnight: " + string(_er)); }
    mt_night_on_new_day(_ctx);
    mt_money_on_new_day(_ctx);
    if (mt_is_host()) { mt_progress_send_all(MT_TO_ALL); }
    var _w = mt_world_state();
    if (mt_is_host()) { _w.st = hours(6); _w.st_night = false; _w.mine_seed = irandom(1000000000); _w.time_sent_frame = -100000; _w.mine_itin = undefined; mt_mines_host_make(); }
    mt_sync_on_new_day(_ctx);
}

// game.save_guard: see MtSync.gml.
function mt_world_save_guard(_ctx) {
    mt_progress_perks_release();
    try { mt_couple_before_save(); }
    catch (_ec) { mmapi_warn_rate_limited("mt_couple_before_save", MT_MOD, "could not keep the couple out of the save: " + string(_ec)); }
    try { mt_items_before_save(); }
    catch (_e) { mmapi_warn_rate_limited("mt_items_before_save", MT_MOD, "could not put the items of other rooms into the save: " + string(_e)); }
    return mt_sync_save_guard(_ctx);
}
