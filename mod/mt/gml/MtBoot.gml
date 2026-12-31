// Mistria Together - co-op multiplayer for Fields of Mistria.
// SPDX-License-Identifier: GPL-3.0-or-later
//
// MtBoot.gml: mod identity, the runtime struct, config, and the per-frame tick.
//
// Every name this mod owns starts with `mt_` (functions), `MT_` (macros) or
// lives in `global.__mt` (state). The game side never opens a socket: it talks
// to the `mistria-together` companion program through small files (MtIpc.gml),
// and the companion does all of the networking.

#macro MT_MOD "mistria_together"
// Pixels in a grid cell. The game's own name for it (OBJECT_CELL_SIZE) is gone in 1.0.9.
#macro MT_CELL 8
#macro MT_VERSION "1.7.3"
// Bumped whenever game-to-game messages change shape. Peers with a different
// value are refused by the companion before they ever reach the game.
#macro MT_PROTO 34
#macro MT_CONFIG_VERSION 2

#macro MT_TO_ALL -1
#macro MT_TO_HOST -2

function __mt_rt() {
    if (global[$ "__mt"] == undefined) {
        global.__mt = {
            registered: undefined,
            ready: false,       // first tick has run (file IO is safe)
            frame: 0,           // ticks since boot, 60 per second
            cfg: undefined,

            // --- ipc (MtIpc.gml) ---
            dir: undefined,
            sid: "",            // this game process' session id
            run: "",            // this game process, for good (sent in `hi`, R7)
            epoch: "",          // the companion's session id ("" = none seen)
            link_alive: false,
            link_hb: -1,
            link_hb_frame: 0,
            link_state: "off",  // companion state: off/idle/hosting/connecting/connected/error
            link_detail: "",
            in_seq: 0,
            out_seq: 0,
            outbox: [],
            game_dirty: true,
            game_written_frame: -100000,
            jump_allowed: false,

            // --- session (MtNet.gml) ---
            online: false,      // welcomed by a hub
            self_id: -1,
            host_id: -1,
            peers: {},          // id string -> peer struct
            peer_ids: [],       // numeric ids, kept in sync with `peers`

            // --- local player (MtPlayers.gml) ---
            in_world: false,
            ever_in_world: false,    // a save has been entered (survives the overnight summary)
            look_key: "",
            look_sent_key: "",
            pose_sent: undefined,
            pose_sent_frame: -100000,
            pose_resends: 0,
            state_sent_key: "",

            // --- world (MtWorld.gml) ---
            world: undefined,

            // --- menu (MtMenu.gml) ---
            control_seq: 0,
            menu_mode: "off",
            title_boot: true,
            title_button: undefined,

            // --- ui (MtUi.gml) ---
        };
    }
    return global.__mt;
}

// Names this game process. Unlike `sid` it never changes while the game runs,
// so a host can tell a reconnect from a second copy of a farmhand (R7).
function mt_run_id() {
    var _rt = __mt_rt();
    if (_rt.run == "") {
        _rt.run = string(floor(date_current_datetime() * 86400000) % 100000000000) + "-" + string(get_timer() % 1000000);
    }
    return _rt.run;
}

function mt_log(_msg) {
    mmapi_log_info(MT_MOD, _msg);
}

function mt_warn(_msg) {
    mmapi_log_warn(MT_MOD, _msg);
}

// Lazy, versioned config (mod_data/mistria_together/mistria_together.json).
function mt_config() {
    var _rt = __mt_rt();
    if (_rt.cfg != undefined) { return _rt.cfg; }
    var _src = mmapi_config_read_valid(MT_MOD, MT_CONFIG_VERSION);
    var _relay = _src[$ "relay"];
    _rt.cfg = {
        // Draw each player's name above their head.
        name_tags: mmapi_config_bool(_src, "name_tags", true),
        // Passwords remembered per address for locked farms (a host's own
        // password is stored with its farm, in the host tag).
        join_passwords: is_struct(_src[$ "join_passwords"]) ? _src.join_passwords : {},
        // Host through this relay server instead of from this computer ("" = direct).
        relay: is_string(_relay) ? string_trim(_relay) : "",
        // Personal connection profiles. The label is user-entered, not a
        // verified Steam identity; endpoint resolution is delegated to Rust.
        friends: mt_config_friends(_src[$ "friends"]),
        // How far behind real time other players are drawn, in frames. Higher
        // is smoother on bad connections, lower is more immediate.
        // (`smoothing_frames` before 1.6.3, whose default of 7 every file has.)
        draw_delay: mmapi_config_number(_src, "draw_delay", (is_numeric(_src[$ "smoothing_frames"]) && _src.smoothing_frames != 7) ? clamp(_src.smoothing_frames, 2, 30) : 5, 2, 30),
        // Frames between position updates (3 = 20 per second).
        send_interval: mmapi_config_number(_src, "send_interval", 3, 1, 10),
        // Newer versions install themselves when the game is closed (the helper reads this).
        auto_update: mmapi_config_bool(_src, "auto_update", true),
        // Keep the game running when the window loses focus while online.
        no_focus_pause: mmapi_config_bool(_src, "no_focus_pause", true),
        // This computer's random number, by which a host's ban knows it (MtFarm.gml).
        player_id: is_string(_src[$ "player_id"]) ? string_copy(_src.player_id, 1, 40) : "",
    };
    mmapi_config_write(MT_MOD, MT_CONFIG_VERSION, _rt.cfg);
    return _rt.cfg;
}

// Keep only well-formed friend entries; a hand-edited config must not break menus.
function mt_config_friends(_raw) {
    var _out = [];
    if (!is_array(_raw)) { return _out; }
    for (var _i = 0; _i < array_length(_raw); _i++) {
        var _e = _raw[_i];
        if (is_struct(_e) && is_string(_e[$ "name"]) && is_string(_e[$ "address"])) { array_push(_out, _e); }
    }
    return _out;
}

function mt_is_host() {
    var _rt = __mt_rt();
    return _rt.online && _rt.self_id == _rt.host_id;
}

function mt_is_guest() {
    var _rt = __mt_rt();
    return _rt.online && _rt.self_id != _rt.host_id;
}

// True while a save is loaded and the player exists in a room.
function mt_in_world() {
    return instance_exists(obj_ari) && GRID != undefined && ARI != undefined;
}

function mt_tick_error(_part, _e) {
    mmapi_warn_rate_limited("mt_tick_" + _part, MT_MOD, "the " + _part + " step failed: " + string(_e));
    // Counted per step, for the rig: the warning above is rate limited and
    // the game's output reaches its log late.
    var _rt = __mt_rt();
    if (_rt[$ "tick_errors"] == undefined) { _rt.tick_errors = {}; }
    _rt.tick_errors[$ _part] = (_rt.tick_errors[$ _part] ?? 0) + 1;
}

// The per-frame tick, queued with mmapi_register. Runs from the Game object's
// begin_step, so it only runs while a save is loaded (never on the title).
function mt_tick() {
    var _rt = __mt_rt();
    _rt.frame += 1;
    if (!_rt.ready) {
        _rt.ready = true;
        mt_config();
        if (_rt.dir == undefined) { mt_ipc_init(); }
        mt_menu_free_title_button();
        mt_log("Mistria Together " + MT_VERSION + " ready, ipc dir " + string(_rt.dir));
    }

    var _in_world = mt_in_world();
    if (_in_world != _rt.in_world) {
        _rt.in_world = _in_world;
        if (_in_world) {
            _rt.ever_in_world = true;
            try { mt_dev_check_tick("world_entered"); mt_farm_on_world_entered(); } catch (_e) { mt_tick_error("world_entered", _e); }
        }
        _rt.game_dirty = true;
    }

    // Each part on its own (V14): one that throws every frame must not stop
    // the others, least of all the sending at the end.
    try { mt_ipc_pump(); } catch (_e) { mt_tick_error("pump", _e); }
    try { mt_farm_tick_fatal(); } catch (_e) { mt_tick_error("farm_fatal", _e); }
    if (_in_world && _rt.frame % 60 == 0) {
        try { mt_steam_check_join(); } catch (_e) { mt_tick_error("steam_join", _e); }
    }
    if (_in_world) { try { mt_farm_tick_first_save(); } catch (_e) { mt_tick_error("farm_first_save", _e); } }
    if (_in_world) { try { mt_farm_tick_exit_page(); } catch (_e) { mt_tick_error("farm_exit_page", _e); } }
    if (_in_world) { try { mt_host_tick_new(); } catch (_e) { mt_tick_error("host_new", _e); } }
    if (_in_world) { try { mt_farm_wrap_exit(); } catch (_e) { mt_tick_error("farm_exit", _e); } }
    try { mt_farm_tick_offline(); } catch (_e) { mt_tick_error("farm_offline", _e); }
    try { mt_farm_tick_sent_away(); mt_farm_tick_out(); } catch (_e) { mt_tick_error("farm_out", _e); }
    if (_in_world) {
        try { mt_map_tick(); } catch (_e) { mt_tick_error("map", _e); }
        try { mt_journal_tick(); } catch (_e) { mt_tick_error("journal", _e); }
        try { mt_screen_tick_errors(); } catch (_e) { mt_tick_error("screen", _e); }
    }

    if ((!_rt.online || mt_net_silent()) && _in_world) {
        try { mt_items_hold_cut_off(); } catch (_e) { mt_tick_error("cut_off_items", _e); }
    }
    if (_in_world) { try { mt_night_tick_health(); } catch (_e) { mt_tick_error("health", _e); } }
    try { mt_couple_always_tick(); } catch (_e) { mt_tick_error("couple_day", _e); }
    // Before the pose is sent, so that nobody sees a sleeper stand for a moment. Also
    // offline: whoever lay in bed when the connection dropped gets up.
    try { mt_bed_tick(); } catch (_e) { mt_tick_error("bed", _e); }
    if (_rt.online) {
        if (_in_world) {
            try { mt_players_tick(); } catch (_e) { mt_tick_error("players", _e); }
            try { mt_world_tick(); } catch (_e) { mt_tick_error("world", _e); }
        } else {
            try { mt_players_away(); } catch (_e) { mt_tick_error("players_away", _e); }
        }
        if (!_in_world && mt_is_host() && array_length(_rt.peer_ids) > 0) {
            try { mt_world_tick_summary(); } catch (_e) { mt_tick_error("summary", _e); }
            try { mt_sync_send_tick(true); } catch (_e) { mt_tick_error("summary_world", _e); }
        }
        try { mt_night_tick(); } catch (_e) { mt_tick_error("night", _e); }
        try { mt_couple_tick(); } catch (_e) { mt_tick_error("couple", _e); }
        try { mt_net_tick(); } catch (_e) { mt_tick_error("net", _e); }
    }

    try { mt_ipc_flush(); } catch (_e) { mt_tick_error("flush", _e); }
    try { mt_dev_tick(); } catch (_e) { mt_tick_error("dev", _e); }
}

// Back on the title screen: the session is over.
function mt_on_title_entered(_ctx) {
    var _rt = __mt_rt();
    if (_rt.ready) {
        _rt.in_world = false;
        _rt.ever_in_world = false;
        _rt.ready = false;
        mt_net_reset("left the game");
        mt_ipc_write_game(true);
    }
    mt_farm_on_title();
    // A save loaded again is the morning again: nothing is mined yet.
    _rt.mine_keep = undefined;
    if (struct_exists(_rt, "mines")) { struct_remove(_rt, "mines"); }
    mt_menu_on_title(_ctx);
    mt_dev_on_title(_ctx);
}

function mt_register() {
    var _rt = __mt_rt();
    if (_rt.registered != undefined) { return; }
    _rt.registered = true;

    mmapi_register(mt_tick);
    mt_farm_register();
    mmapi_on("game.title_entered", mt_on_title_entered);
    mmapi_on("ui.menu_opened", mt_progress_guard_menus);
    mmapi_on("ui.menu_opened", mt_progress_rank_on_menu);
    mmapi_on("ui.menu_opened", mt_progress_perks_on_menu);
    mmapi_on("ui.menu_opened", mt_money_on_menu);
    mmapi_guard("items.use_guard", mt_progress_guard_decor);
    mmapi_guard("dialogue.romance_prompt_guard", mt_progress_guard_romance);
    mmapi_on("instance.created", mt_progress_guard_plate, { object: obj_farm_plate });
    mmapi_on("ui.draw_gui", mt_ui_draw_gui);
    mmapi_on("game.new_day", mt_world_on_new_day);
    mmapi_on("player.died", mt_night_on_died);
    mmapi_on("museum.donate_item", mt_progress_on_donate);
    mmapi_on("items.dropped", mt_items_on_dropped);
    mmapi_on("instance.created", mt_items_on_created, { object: obj_item });
    mmapi_on("dungeon.runner_created", mt_mines_on_runner_created);
    mmapi_on("dungeon.room_build_begin", mt_mines_on_build_begin);
    mmapi_on("dungeon.floor_built", mt_mines_on_floor_built);
    mmapi_filter("dialogue.line", mt_couple_filter_line);
    mmapi_override("object.interact", mt_night_on_interact);
    mmapi_filter("player.gold_delta", mt_money_filter_gold);
    mmapi_filter("clock.time_advance", mt_world_filter_time_advance);
    mmapi_filter("tool.targets", mt_sync_filter_tool_targets);
    mmapi_guard("game.save_guard", mt_world_save_guard);
}

mmapi_mod_declare(MT_MOD, MT_VERSION);
mt_register();
