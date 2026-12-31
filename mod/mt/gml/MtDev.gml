// Mistria Together - MtDev.gml: developer / test automation hooks.
// SPDX-License-Identifier: GPL-3.0-or-later
//
// Completely inert unless the game is started with the environment variable
// MISTRIA_TOGETHER_DEV set. The end-to-end test rig (tools/rig) uses it to
// start a game without touching the UI, to drive the player around, and to
// read back what the mod sees, so two real game instances can be tested
// against each other headlessly.
//
//   MISTRIA_TOGETHER_DEV=new|continue   start a new game / load the latest save
//   MISTRIA_TOGETHER_DEV=menu-*         stay at the title
//   MISTRIA_TOGETHER_DEV_NAME=<name>    character name for a new game
//   MISTRIA_TOGETHER_DEV_LOOK=<n>       vary the default look (hair / outfit colour)
//
// While enabled the mod also executes commands appended to
// <ipc dir>/dev_cmd_<n>.json and dumps its state to <ipc dir>/dev_state.json.

function mt_dev_state() {
    if (global[$ "__mt_dev"] == undefined) {
        var _mode = environment_get_variable("MISTRIA_TOGETHER_DEV");
        global.__mt_dev = {
            enabled: is_string(_mode) && _mode != "",
            mode: _mode,
            started: false,
            cmd_seq: 0,
            move: undefined,
            log: [],
            trace: [],
        };
    }
    return global.__mt_dev;
}

function mt_dev_lan(_lan) {
    return __mt_rt()[$ "dev_lan"] ?? _lan;
}

function mt_dev_steam(_steam) {
    return __mt_rt()[$ "dev_steam"] ?? _steam;
}

function mt_dev_on_title(_ctx) {
    var _dev = mt_dev_state();
    if (!_dev.enabled) { return; }
    // A "title" game serves commands at the title from the start; any other
    // game does once it comes back to the title (a scenario reloading it).
    if (_dev.mode == "title" || _dev.started) {
        // Always a new loop: loading a save can drop the old chain before it
        // sees the world, and the game would then take no more commands. A
        // second live loop does no harm.
        new_chain().join(LinkId.Timer, 30).append(LinkId.Function, mt_dev_title_loop);
        return;
    }
    if (_dev.started) { return; }
    if (string_copy(_dev.mode, 1, 5) == "menu-") {
        _dev.started = true;
        return;
    }
    _dev.started = true;
    new_chain()
        .join(LinkId.Timer, 30)
        .append(LinkId.Function, mt_dev_autostart);
}

function mt_dev_autostart() {
    var _dev = mt_dev_state();
    try {
        var _menu = ANCHOR.get_menu(Menu.Title);
        if (_menu != undefined) { _menu.close(); }
    } catch (_e) {}

    if (_dev.mode == "continue") {
        var _saves = Setup.save_manager.get_saves_ordered();
        if (array_length(_saves) > 0) {
            var _bundle = Setup.save_manager.manifest.get(_saves[0]);
            var _state = LoadState.Load(_bundle);
            patch_save(_state.loader);
            Setup.enter_game(_state);
            return;
        }
    }

    global.__story_enabled = false;     // skip the prologue
    var _name = environment_get_variable("MISTRIA_TOGETHER_DEV_NAME");
    if (!is_string(_name) || _name == "") { _name = "Tester"; }
    var _preset = create_default_player_animation_assets();
    var _look = environment_get_variable("MISTRIA_TOGETHER_DEV_LOOK");
    if (is_string(_look) && _look != "") {
        var _n = real(_look);
        for (var _i = 0; _i < _preset.assets.count(); _i++) {
            var _asset = _preset.assets.get(_i);
            if (_i > 0) { _asset.lut_index = 1 + ((_asset.lut_index + _n * 7) % 12); }
        }
        _preset.skin_tone = _n % 6;
    }
    Setup.enter_game(LoadState.New({
        name: _name,
        farm_name: _name + " Farm",
        pronouns: default_pronouns(),
        presets: List(_preset),
        preset_index_selected: 0,
        birthday: DEFAULT_ARI_BIRTHDAY,
    }));
}

// Test rig only: make a running game look freshly booted, so the next
// scenario does not have to start a new process (about 20 s each). The harness
// calls this on the title screen, with the companion stopped and this
// instance's saves and mod_data already deleted.
function mt_dev_reset(_cmd) {
    if (mt_in_world()) { throw "reset: still in a world"; }
    var _dev = mt_dev_state();
    var _rt = __mt_rt();

    // Every popup: get_menu finds only the first of several, and one left open
    // pauses the next scenario's game from its first frame.
    for (var _i = ANCHOR.open_menus.count() - 1; _i >= 0; _i--) {
        var _popup = ANCHOR.open_menus.get(_i);
        if (_popup.type == Menu.Popup) { _popup.close(); }
    }
    // The deleted saves must also leave the game's own lists.
    var _keys = Setup.save_manager.manifest.keys();
    for (var _k = 0; _k < array_length(_keys); _k++) { Setup.save_manager.manifest.remove(_keys[_k]); }
    Setup.load_menu_data = List();

    // Everything the mod keeps per run. What stays: hook and hotkey
    // registrations, the ipc folder and the title button.
    var _modules = ["farm", "money", "sync", "items", "bag", "arrive", "arrive_loc", "dev_no_step", "night", "mines", "progress", "story", "couple", "lying", "woke_side", "wed_ours", "wed_name", "naming", "mp",
        "session_password", "host_setup", "host_new", "join_addr", "ui_page", "ui_input", "menu_opening",
        "host_error_shown", "session_asked", "flush_fail", "dev_fail_writes", "dev_fail_control", "control_wait", "dev_hold_apply", "dev_corrupt_batch", "dev_apply_throws", "dev_tick_throws", "tick_errors", "dev_ghost_draw_fails", "dev_chest_wait", "game_wake", "dev_lan", "dev_steam", "dev_people", "dev_fade", "dev_update", "dev_update_by_hand", "update_told", "steam_join_seen", "join_after", "beat_at", "beat_last", "session_access", "dev_esc", "text_escaped", "pending_join", "pending_friend_addr", "dev_keys", "dev_gv", "dev_mods", "mine_keep", "arena_won", "heard_frame", "batch_tries", "pose_all_frame", "money_seq", "tree_got", "rank_owed", "rank_got", "dev_lose_tree", "dev_lose_rank", "dev_slow", "dev_menu", "pause_left", "herd", "seal_owed", "house_owed", "house_done", "room_again", "stamina_left", "scroll_away"];
    for (var _m = 0; _m < array_length(_modules); _m++) {
        if (struct_exists(_rt, _modules[_m])) { struct_remove(_rt, _modules[_m]); }
    }
    mt_net_reset("dev reset");
    _rt.cfg = undefined;
    _rt.world = undefined;
    _rt.ready = false;
    _rt.frame = 0;
    _rt.in_world = false;
    _rt.ever_in_world = false;
    _rt.menu_mode = "off";
    _rt.link_alive = false;
    _rt.link_state = "off";
    _rt.link_detail = "";
    _rt.link_hb = -1;
    _rt.link_hb_frame = 0;
    _rt.epoch = "";
    _rt.sid = string(irandom(899999) + 100000) + string(floor(get_timer()) % 100000);
    _rt.in_seq = 0;
    _rt.out_seq = 0;
    _rt.outbox = [];
    _rt.game_dirty = true;
    _rt.game_written_frame = -100000;
    _rt.jump_allowed = false;
    _rt.pose_sent_frame = -100000;
    mt_config();
    mt_ipc_write_game(true);

    _dev.log = [];
    _dev.trace = [];
    _dev.move = undefined;
    _dev.mode = _cmd.mode;
    _dev.started = _cmd.mode != "title";
    if (_cmd.mode == "title") {
        // As a freshly booted title screen: tell the new companion to idle, and
        // move the heartbeat once it has seen the game, which is what pairs them.
        _dev.waking = true;
        new_chain()
            .join(LinkId.Timer, 45)
            .append(LinkId.Function, mt_dev_reset_wake);
    } else {
        new_chain()
            .join(LinkId.Timer, 5)
            .append(LinkId.Function, mt_dev_autostart);
    }
}

// Test rig: a received world snapshot is not applied while this is on, as when
// a shop or dialogue stays open (dev command hold_apply).
function mt_dev_holds_apply() {
    return __mt_rt()[$ "dev_hold_apply"] == true;
}

// Test rig: the next inbound message batch reads as damaged (R8).
// Applying a snapshot throws outside the per-location loads (dev command
// apply_throws).
function mt_dev_check_apply_throws() {
    if (__mt_rt()[$ "dev_apply_throws"] == true) { throw "dev: apply_throws"; }
}

// Test rig: one named per-frame step throws every frame (dev command
// tick_throws), to show the other steps still run (V14).
function mt_dev_check_tick(_part) {
    if (__mt_rt()[$ "dev_tick_throws"] == _part) { throw "dev: tick_throws " + _part; }
}

function mt_dev_corrupts_batch() {
    var _rt = __mt_rt();
    if (_rt[$ "dev_corrupt_batch"] != true) { return false; }
    _rt.dev_corrupt_batch = false;
    return true;
}

// Test rig: drawing another player throws (R5).
function mt_dev_check_ghost_draw() {
    if (__mt_rt()[$ "dev_ghost_draw_fails"] == true) { throw "dev: ghost draw fails"; }
}

function mt_dev_reset_wake() {
    var _rt = __mt_rt();
    mt_dev_state().waking = false;
    mt_menu_set("off");
    _rt.game_wake = (_rt[$ "game_wake"] ?? 0) + 1;
    mt_ipc_write_game(true);
}

// Test rig: message batches fail to write (dev command ipc_fail, N6).
function mt_dev_fails_write(_name) {
    var _rt = __mt_rt();
    if ((_rt[$ "dev_fail_writes"] ?? 0) <= 0 || string_copy(_name, 1, 2) != (_rt[$ "dev_fail_control"] == true ? "co" : "g_")) { return false; }
    _rt.dev_fail_writes -= 1;
    return true;
}

// Test rig: a snapshot location no guest can load (dev command corrupt_snapshot, N7).
function mt_dev_snapshot_data(_loc, _data) {
    if (mt_sync_state()[$ "dev_corrupt"] != _loc) { return _data; }
    return { object_list: "corrupt", inventories: "corrupt", size_x: -1, size_y: -1 };
}

// Test rig: keep arriving world changes for later (dev command hold_world), so
// that two games can change the same thing unaware.
function mt_dev_holds_change(_peer, _t, _d) {
    var _s = mt_sync_state();
    if (!is_array(_s[$ "dev_held"])) { return false; }
    array_push(_s.dev_held, [_peer, _t, _d]);
    return true;
}

function mt_dev_note(_text) {
    var _dev = mt_dev_state();
    if (!_dev.enabled) { return; }
    array_push(_dev.log, string(_text));
    while (array_length(_dev.log) > 40) { array_delete(_dev.log, 0, 1); }
}

// Runs one dev command and returns its result (a plain struct or undefined).
// The shipping bin standing in the current grid (a stale one from a replaced
// world can come first in the game's list, X58), else the first.
function mt_dev_bin() {
    var _bins = shipping_bins();
    for (var _i = 0; _i < _bins.count(); _i++) {
        var _b = _bins.get(_i);
        var _x = _b.top_left_x;
        var _y = _b.top_left_y;
        if (_x >= 0 && _y >= 0 && _x < GRID.dims.x && _y < GRID.dims.y && GRID.node_parent[GRID.node_index_for_cell(_x, _y)] == _b) { return _b; }
    }
    return _bins.first();
}

function mt_dev_run(_cmd) {
    var _dev = mt_dev_state();
    var _val = undefined;
    switch (_cmd[$ "cmd"]) {
        case "tp":
            // Not ari_teleport_to_room: its animation costs 2 s, twice in
            // almost every scenario. An instant room change does the same.
            var _trip = TaxiItinerary(location_id_to_gm_room(string_to_location_id(_cmd.room)), _cmd[$ "dyn"]);
            _trip.set_instant(true);
            _trip.set_exact_position(_cmd.x, _cmd.y);
            // Scenarios count on standing exactly there; `aside`: as through a door.
            __mt_rt().dev_no_step = _cmd[$ "aside"] != true;
            TAXI.taxi_player(_trip);
            break;
        case "pos":
            obj_ari.x = _cmd.x;
            obj_ari.y = _cmd.y;
            break;
        case "key":
            // Hold a game input (playtest bridge) for `frames` frames, through
            // the game's own input code: the bound key reads as held.
            // `keys` (a list) holds several at once, e.g. Up and Right.
            var _names = _cmd[$ "keys"] ?? [_cmd.key];
            var _kids = [];
            for (var _ki = 0; _ki < array_length(_names); _ki++) {
                var _kid = mt_dev_input_id(_names[_ki]);
                if (_kid == undefined) { throw "unknown input " + string(_names[_ki]); }
                array_push(_kids, _kid);
            }
            mt_dev_input_hook();
            var _kq = __mt_rt()[$ "dev_keys"] ?? [];
            for (var _ki = 0; _ki < array_length(_kids); _ki++) {
                array_push(_kq, { id: _kids[_ki], left: max(1, _cmd[$ "frames"] ?? 1), first: true });
            }
            __mt_rt().dev_keys = _kq;
            break;
        case "move":
            // Glide the player by (dx, dy) pixels per frame for `frames` frames.
            _dev.move = { dx: _cmd.dx, dy: _cmd.dy, frames: _cmd.frames };
            break;
        case "room_compare":
            // Every room but the farm, written by the sliced serializer and by
            // the game's own: how many differ. `budget` 0 stops after each column.
            var _rcj = {};
            var _rcn = 0;
            var _rcbad = [];
            for (var _rci = 0; _rci < LocationId.LEN; _rci++) {
                if (_rci == LocationId.Dungeon || _rci == LocationId.Farm || GRIDS[_rci] == undefined || LOCATIONS[_rci].serializable == false) { continue; }
                var _rct = undefined;
                while (_rct == undefined) {
                    _rct = mt_sync_job_room(_rcj, GRIDS[_rci], _rci, 0);
                    // As the game does between two frames.
                    var _rcp = GRIDS[_rci].node_parent;
                    for (var _rck = 0; _rck < array_length(_rcp); _rck += 7) { if (_rcp[_rck] != undefined) { _rcp[_rck].last_update = -5; } }
                }
                _rcn += 1;
                if (json_stringify(json_parse(_rct)) != json_stringify(json_parse(json_stringify(mt_sync_grid_data(GRIDS[_rci]).data)))) { array_push(_rcbad, _rci); }
            }
            _val = { rooms: _rcn, bad: _rcbad };
            break;
        case "digest":
            _val = { lines: mt_sync_digest(_cmd[$ "scope"] ?? "near", _cmd[$ "radius"] ?? 14) };
            break;
        case "clock":
            // set: move session time (host) or the local clock (forward only);
            // jump: call CLOCK.jump as a recipe does (wrapped while online), `late`: as
            // waking up late does;
            // st: set session time directly on the host.
            var _w = mt_world_state();
            if (_cmd[$ "set"] != undefined) {
                if (mt_is_host() && _w.st_active) { _w.st = _cmd.set; _w.time_sent_frame = -100000; }
                else { mt_clock_jump_real(_cmd.set); }
            }
            if (_cmd[$ "jump"] != undefined) {
                var _was_eod = ARI.end_of_day_status;
                if (_cmd[$ "late"] == true) { ARI.end_of_day_status = EndOfDayStatus.Fainted; }
                CLOCK.jump(_cmd.jump);
                ARI.end_of_day_status = _was_eod;
            }
            _val = {
                clk: CLOCK.time, cal: CALENDAR.time, paused: game_paused(),
                st: floor(_w.st), driven: mt_world_clock_driven(),
                mpd: MINUTES_PER_DAY,
            };
            break;
        case "bed":
            // sleep: lie down in the first bed of this home (as the bed popup's
            // Sleep button does); get_up: cancel.
            if (_cmd.action == "get_up") { mt_night_get_up(); break; }
            var _bed = undefined;
            for (var _bi = 0; _bi < GRID.node_len && _bed == undefined; _bi++) {
                if (GRID.node_object_id[_bi] == undefined) { continue; }
                var _bp = GRID.node_parent[_bi];
                if (_bp.prototype.bed_kind != undefined) { _bed = _bp; }
            }
            if (_bed == undefined) { throw "no bed in this room"; }
            mt_night_go_bed(_bed);
            break;
        case "faint":
            mt_night_end_day(EndOfDayStatus.Fainted);
            break;
        case "night_unready_run":
            // The night starts for a player who is neither in bed nor held (got
            // up just as it began): the host counts as ready without being it.
            var _nur = mt_night_state();
            _nur.ready[$ string(__mt_rt().self_id)] = true;
            mt_night_host_check();
            break;
        case "renown_gold":
            // Renown for the next summary, as gold earned gives it (EodMenu.gml): enough
            // for a level-up, whose reward popup waits for the player.
            ARI.pending_renown_entries.push(RenownEntry.Gold(_cmd[$ "gold"] ?? 9999));
            break;
        case "summary_next":
            // Tap the overnight summary's next-day button if it can be used.
            var _eod = ANCHOR.get_menu(Menu.Eod);
            if (_eod == undefined || _eod[$ "next_day_button"] == undefined) { _val = { tapped: false, why: "no button" }; break; }
            if (!_eod.next_day_button.is_unlocked()) {
                // Pressed already: a renown level-up shows a reward popup that waits
                // for the player (RenownSequenceMenu.gml); dismiss it as a player would.
                var _rp = ANCHOR.get_menu(Menu.Popup);
                if (ANCHOR.get_menu(Menu.RenownSequence) != undefined && _rp != undefined) { _rp.close(); _val = { tapped: false, why: "closed the level-up popup" }; break; }
                _val = { tapped: false, why: "locked" };
                break;
            }
            ANCHOR.tap_node(_eod.next_day_button);
            _val = { tapped: true };
            break;
        case "night_state":
            _val = mt_night_dev_state();
            break;
        case "title_join":
            mt_farm_begin_join(_cmd.addr, _cmd[$ "name"] ?? "", true, _cmd[$ "adopt"] == true);
            break;
        case "title_load":
            // What the normal load menu does: continue the newest save.
            var _tl = Setup.save_manager.get_saves_ordered();
            // Or the one whose file name holds `file`.
            var _tw = _tl[0];
            for (var _ti = 0; _ti < array_length(_tl); _ti++) {
                if (_cmd[$ "file"] != undefined && string_pos(_cmd.file, string(_tl[_ti])) > 0) { _tw = _tl[_ti]; }
            }
            var _tb = Setup.save_manager.manifest.get(_tw);
            var _ts = LoadState.Load(_tb);
            patch_save(_ts.loader);
            mt_farm_close_title();
            Setup.enter_game(_ts);
            break;
        case "reset":
            mt_dev_reset(_cmd);
            break;
        case "title_new":
            // What New Game on the title screen does.
            mt_farm_close_title();
            mt_dev_autostart();
            break;
        case "farm_settings":
            // What would be saved with the loaded farm.
            var _fsm = mt_money_state();
            _val = { wallet: _fsm.mode, pending: _fsm.pending, ledger: _fsm.ledger, farmhands: array_length(struct_get_names(_fsm.ledger)),
                     mines: mt_farm_state()[$ "mines_pref"] != false, paid_day: _fsm.paid_day };
            break;
        case "exit_unsaved":
            // To the title as a crash would leave things: nothing is saved.
            __mt_rt().exit_real();
            break;
        case "quit_to_title":
            Game.exit_to_menu();
            break;
        case "save":
            var _sp = exact_save_path(Game.unique_identifier, _cmd[$ "manual"] != undefined, _cmd[$ "manual"]);
            ARI.save_position = player_wake_position();
            save_game(_sp);
            _val = { path: _sp, exists: file_exists(_sp) };
            break;
        case "save_info":
            _val = { ident: mt_farm_id(), tag: mt_farm_state().tag, adopted: mt_sync_state().adopted, name: string(ARI.name), gold: ARI.gold };
            break;
        case "guard_check":
            var _gs = mt_sync_state();
            var _was = _gs.adopted;
            _gs.adopted = _cmd.adopted == true;
            _val = { result: mt_farm_save_guard() };
            _gs.adopted = _was;
            break;
        case "museum_fill":
            // Every museum item but the last `leave` (default 1) counted as
            // donated, as register_item_to_museum does (no hook: for the
            // host before anyone joins). Returns how many are left.
            var _mfl = [];
            for (var _mfi = 0; _mfi < ItemId.LEN; _mfi++) {
                if (MUSEUM_DATA.museum_items[_mfi] && !MUSEUM_PROGRESS[_mfi]) { array_push(_mfl, _mfi); }
            }
            var _mfk = _cmd[$ "leave"] ?? 1;
            for (var _mfj = 0; _mfj < array_length(_mfl) - _mfk; _mfj++) { register_item_to_museum(_mfl[_mfj]); }
            _val = { left: min(_mfk, array_length(_mfl)) };
            break;
        case "museum_done":
            // Is the museum full, as Requirement.CompletedMuseum checks it
            // (Requirements.gml), and how many items are missing.
            var _mdm = 0;
            for (var _mdi = 0; _mdi < ItemId.LEN; _mdi++) {
                if (MUSEUM_DATA.museum_items[_mdi] && !MUSEUM_PROGRESS[_mdi]) { _mdm += 1; }
            }
            _val = { done: _mdm == 0, missing: _mdm };
            break;
        case "donate":
            // As the museum menu does: donate the first museum-eligible item id given.
            var _donate = undefined;
            if (_cmd[$ "item"] != undefined) { _donate = string_to_item_id(_cmd.item); }
            for (var _wg = 0; _wg < MuseumWing.LEN && _donate == undefined; _wg++) {
                var _wk = MUSEUM_DATA.data[_wg].sets.keys();
                for (var _sk = 0; _sk < array_length(_wk) && _donate == undefined; _sk++) {
                    var _its = MUSEUM_DATA.data[_wg].sets.get(_wk[_sk]).items;
                    for (var _ii = 0; _ii < array_length(_its); _ii++) {
                        if (MUSEUM_PROGRESS[_its[_ii]] != true) { _donate = _its[_ii]; break; }
                    }
                }
            }
            donate_item_to_museum(_donate);
            _val = { item: item_id_to_string(_donate) };
            break;
        case "donate_set":
            // Donate every item of the first museum set that has items left.
            var _dn = 0;
            for (var _dw = 0; _dw < MuseumWing.LEN && _dn == 0; _dw++) {
                var _dk = MUSEUM_DATA.data[_dw].sets.keys();
                for (var _ds = 0; _ds < array_length(_dk) && _dn == 0; _ds++) {
                    var _di = MUSEUM_DATA.data[_dw].sets.get(_dk[_ds]).items;
                    if (array_length(_di) == 0) { continue; }
                    for (var _dj = 0; _dj < array_length(_di); _dj++) {
                        if (MUSEUM_PROGRESS[_di[_dj]] != true) { donate_item_to_museum(_di[_dj]); _dn += 1; }
                    }
                }
            }
            _val = { donated: _dn };
            break;
        case "inv_total":
            var _it2 = 0;
            for (var _is2 = 0; _is2 < ARI.inventory.slots.count(); _is2++) {
                var _sl2 = ARI.inventory.slots.get(_is2);
                if (_sl2.item != undefined) { _it2 += _sl2.count; }
            }
            _val = { total: _it2 };
            break;
        case "mine_depth":
            MAXIMUM_REACHED_DUNGEON_LEVEL = _cmd.level;
            break;
        case "animals":
            // List animals; with `pet`, pet the first one that can be.
            var _al = get_all_animals();
            _val = { count: _al.count(), animals: [] };
            for (var _ai = 0; _ai < _al.count(); _ai++) {
                var _an = _al.get(_ai);
                if (_cmd[$ "pet"] == true && _an.can_pet()) { _an.pet(); }
                array_push(_val.animals, { idx: _an.idx, pat: _an.has_been_pat, eaten: _an.has_eaten, hp: _an.heart_points });
            }
            break;
        case "fake_versions":
            // What this game claims in its `hi`: a game version string and a
            // mod list ({name: version}), to test the refusal and the warning.
            if (is_string(_cmd[$ "gv"])) { __mt_rt().dev_gv = _cmd.gv; }
            if (is_struct(_cmd[$ "mods"])) { __mt_rt().dev_mods = _cmd.mods; }
            mt_players_send_hello(MT_TO_ALL);
            break;
        case "animal_hold":
            // Pick up the first animal of this room, as its Interact does.
            if (instance_number(obj_player_animal) == 0) { _val = { held: false }; break; }
            var _hold = instance_find(obj_player_animal, 0);
            _hold.fsm.change_state(AnimalState.Held);
            _val = { held: true, idx: _hold.me.idx };
            break;
        case "animals_drawn":
            // The animals drawn in this room: idx -> x, y, animation, way it looks, state.
            _val = {};
            var _aw = get_all_animals();
            for (var _awi = 0; _awi < _aw.count(); _awi++) {
                var _awa = _aw.get(_awi);
                if (_awa.instance == undefined || !instance_exists(_awa.instance)) { continue; }
                _val[$ string(_awa.idx)] = [_awa.instance.x, _awa.instance.y, _awa.animation, _awa.cardinality, _awa.instance.fsm.current_state_id()];
            }
            break;
        case "animal_put":
            find_animal(ARI.held_animal_id).instance.put_down();
            break;
        case "animal_add":
            // One bought like this while connected would be known to this game only.
            if (__mt_rt().online && get_all_animals().count() > 0) { _val = { count: get_all_animals().count() }; break; }
            _val = mt_dev_animal_add(_cmd[$ "building"] ?? "small_coop");
            break;
        case "animal_rooster":
            // A rooster in the first coop, beside the dev hen.
            var _rb = get_buildings().find_value(function(_b) { return _b.prototype.player_building_kind == PlayerBuildingKind.Stable; });
            if (_rb == undefined) { throw "no coop"; }
            var _rv = ANIMAL_PROTOTYPES[AnimalKind.Chicken].variants.keys();
            var _rk = new PlayerAnimal(AnimalKind.Chicken, _rv[0], Sex.Male);
            _rk.name = "Rocco";
            initialize_new_animal_for_ari(_rk);
            _rb.stable.register(_rk);
            _val = { count: get_all_animals().count() };
            break;
        case "animal_pair":
            // Both breeding treats given, as the treat conversation does
            // (obj_player_animal): the first hen and the first rooster.
            var _pa = get_all_animals();
            var _ph = undefined;
            var _pr = undefined;
            for (var _pi = 0; _pi < _pa.count(); _pi++) {
                var _pv = _pa.get(_pi);
                if (_pv.sex == Sex.Female && _ph == undefined) { _ph = _pv; }
                if (_pv.sex == Sex.Male && _pr == undefined) { _pr = _pv; }
            }
            if (_ph == undefined || _pr == undefined) { throw "need a hen and a rooster"; }
            _ph.ate_breeding_treat = true;
            _pr.ate_breeding_treat = true;
            _ph.breeding_with = _pr.idx;
            _pr.breeding_with = _ph.idx;
            break;
        case "breeding":
            // Fetuses in every stable and animals paired for tonight.
            var _bf = 0;
            var _bp = 0;
            var _bbs = get_buildings();
            for (var _bi = 0; _bi < _bbs.count(); _bi++) {
                var _bb = _bbs.get(_bi);
                if (_bb.prototype.player_building_kind == PlayerBuildingKind.Stable) { _bf += _bb.stable.incubating_fetuses.count(); }
            }
            var _ba = get_all_animals();
            for (var _bj = 0; _bj < _ba.count(); _bj++) { if (_ba.get(_bj).breeding_with != undefined) { _bp += 1; } }
            _val = { fetuses: _bf, paired: _bp };
            break;
        case "animal_hearts":
            // Heart points of the first animal (weeks of petting).
            var _ah = get_all_animals().get(0);
            _ah.heart_points = _cmd.points;
            break;
        case "festival_enter":
            // Enter the first animal at the Animal Festival as the booth's
            // "yes" does (AnimalUtils animal_festival_selection_popup), and
            // score it as the festival scene does (Std get_*_animal_tier).
            var _fa = get_all_animals().get(0);
            ARI.quest_artifacts.insert(format("festival_selected_{AnimalSize}_animal", _fa.prototype.core.size), _fa.idx);
            T2R.write(format("{AnimalSize}_animal_festival_name", _fa.prototype.core.size), _fa.name);
            T2R.write(format("{AnimalSize}_animal_festival_type", _fa.prototype.core.size), _fa.prototype.core.name);
            var _fsel = find_animal(_fa.idx, true);
            var _fsc = animal_festival_score(_fsel.tier(), points_to_animal_heart_level(_fsel.heart_points));
            _val = { idx: _fa.idx, hearts: _fsel.heart_points, score: _fsc,
                reward: score_to_tier_reward_index(QUESTS.get("the_animal_festival").reward_list.first(), _fsc) };
            break;
        case "quest":
            // Is a quest active or done in this player's log, and is a scene playing?
            _val = { active: QUEST_LOG.active.contains_key(_cmd.id), done: QUEST_LOG.completed.contains(_cmd.id), scene: MIST.is_running() };
            break;
        case "mist_sight":
            // `perk`: learn and turn on Mist Sight. Returns today's spot.
            if (_cmd[$ "perk"] == true) { ARI.perks[Perk.MistSight] = true; ARI.perks_active[Perk.MistSight] = true; }
            _val = { index: MIST_SIGHT_ACTIVE_INDEX, perk: ARI.perk_active(Perk.MistSight) };
            break;
        case "festival_score":
            // This player's festival challenge result (what gathering
            // Breath of Spring or Queen Berries leaves in quest_artifacts).
            var _fa2 = ARI.ensure_quest_artifact(_cmd.key);
            _fa2.last_tier = _cmd.tier;
            _val = { tier: _fa2.last_tier };
            break;
        case "req":
            // Does a requirement from requirements.toml pass in this game?
            _val = { pass: requirements_pass(string_to_requirement(_cmd.id)) };
            break;
        case "npc_where":
            // Where every townsperson is in this game (location id).
            _val = { at: {} };
            for (var _ni2 = 0; _ni2 < NpcId.LEN; _ni2++) {
                var _lp = NPCS[_ni2].location_position;
                _val.at[$ npc_id_to_string(_ni2)] = _lp == undefined ? "" : location_id_to_string(_lp.location_id);
            }
            break;
        case "child_tomorrow":
            // A child due tomorrow morning by stork (as the adoption choice
            // sets ARI.pending_child).
            if (_cmd[$ "spouse"] == true && ARI.spouse() == undefined) {
                // Married to Juniper as the wedding's end does (Mist.gml "wedding").
                T2R.write("juniper_status", "spouse");
                NPCS[NpcId.Juniper].report_relationship();
            }
            ARI.pending_child = { due_date: days(get_days(CALENDAR.time) + 1), utero: Utero.Stork };
            report_children_facts();
            break;
        case "children":
            var _sp = ARI.spouse();
            _val = { count: array_length(ARI.children), pending: ARI.pending_child != undefined, scene: MIST.is_running(), popup: ANCHOR.get_menu(Menu.Popup) != undefined,
                outfit: ANCHOR.get_menu(Menu.Customization) != undefined, spouse: _sp == undefined ? "" : npc_id_to_string(_sp) };
            break;
        case "seal":
            // `offer` ({ item: count }) at this room's seal tablet, as its Offer button does. What the seals hold.
            if (_cmd[$ "offer"] != undefined) {
                var _seo = struct_get_names(_cmd.offer);
                var _set = instance_find(obj_seal_tablet, 0);
                for (var _sei = 0; _sei < array_length(_seo); _sei++) { _set.inventory.add(string_to_item_id(_seo[_sei]), _cmd.offer[$ _seo[_sei]]); }
                _set.complete_donation({ close: function() {} });
            }
            // `menu`: this room's tablet is opened, with those items put in and not offered yet.
            if (_cmd[$ "menu"] != undefined) {
                var _sem = instance_find(obj_seal_tablet, 0);
                _sem.interact_callback();
                var _sek = struct_get_names(_cmd.menu);
                for (var _sel = 0; _sel < array_length(_sek); _sel++) { _sem.inventory.add(string_to_item_id(_sek[_sel]), _cmd.menu[$ _sek[_sel]]); }
            }
            // `lay` (with `seal`): puts them there without a tablet.
            if (_cmd[$ "lay"] != undefined) { mt_story_seal_fill(string_to_seal(_cmd.seal), _cmd.lay); }
            _val = mt_story_seals();
            break;
        case "quest_start":
            if (!QUEST_LOG.active.contains_key(_cmd.id)) { QUEST_LOG.start(_cmd.id, _cmd[$ "stage"] ?? 0); }
            break;
        case "ring_in_chest":
            // `count` (1) of `item` (an engagement ring) into the chest rooted at x, y of this room.
            // `take`: all of them out of it.
            var _ric = GRID.node_parent[mt_dev_object_cell(_cmd.x, _cmd.y)].inventory;
            var _rit = string_to_item_id(_cmd[$ "item"] ?? "engagement_ring");
            if (_cmd[$ "take"] != true) { _ric.add(_rit, _cmd[$ "count"] ?? 1); break; }
            for (var _ris = 0; _ris < _ric.size(); _ris++) {
                if (_ric.slot(_ris).item != undefined && _ric.slot(_ris).item.item_id == _rit) { _ric.slot(_ris).drain(); }
            }
            break;
        case "ring_count":
            // `item` (engagement rings) in the chest rooted at x, y of this room.
            var _rci = mt_sync_find_by_root(GRID, _cmd.x, _cmd.y);
            _val = { count: _rci == undefined ? undefined : GRID.node_parent[_rci].inventory.item_id_quantity(string_to_item_id(_cmd[$ "item"] ?? "engagement_ring")) };
            break;
        case "propose":
            // Juniper accepts the ring (process_proposal), then the wedding
            // day picked in the calendar is the first one offered.
            process_proposal(NpcId.Juniper);
            var _cal = ANCHOR.get_menu(Menu.Calendar);
            if (_cal != undefined) { _cal.close(); }
            _val = { wedding: ARI.wedding_date, proposal: ARI.proposal_date };
            break;
        case "outfit_ok":
            // The wedding's outfit screen: Continue, then Yes (Std.gml
            // "customization": close the menu and free its button).
            var _om = ANCHOR.get_menu(Menu.Customization);
            _val = { open: _om != undefined };
            if (_om != undefined) {
                var _op = ANCHOR.get_menu(Menu.Popup);
                if (_op != undefined) { _op.close(); }
                _om.close();
                ANCHOR.free_node(_om.continue_button);
            }
            break;
        case "popup_close":
            // Press the open game popup's OK / Close (as a player would).
            var _pc = ANCHOR.get_menu(Menu.Popup);
            _val = { closed: _pc != undefined };
            // Tap its last button (OK, Confirm, Next; a plain close
            // would skip the button's callback, which a scene may wait for).
            if (_pc != undefined) {
                var _pb = _pc[$ "buttons"];
                // `index`: that button instead (a quest turn-in's Start is
                // button 1, as the game's own story test taps it).
                var _pbi = is_numeric(_cmd[$ "index"]) ? _cmd.index : (_pb == undefined ? 0 : _pb.count() - 1);
                if (_pb != undefined && _pb.count() > _pbi) { ANCHOR.tap_node(_pb.get(_pbi)); } else { _pc.close(); }
            }
            break;
        case "date_start":
            // A park date with Celine, as accepting one does (Dates.gml
            // run_date -> start_date_cutscene).
            start_date_cutscene(NpcId.Celine, Date.Park);
            break;
        case "date_info":
            // Celine's heart points and this player's date history.
            _val = { hearts: NPCS[NpcId.Celine].heart_points, dates: array_length(ARI.date_history), scene: MIST.is_running() };
            break;
        case "legendary":
            // This player's legendary fish of a season: caught yet? `catch`
            // marks it as landing it does (Fish.gml LegendaryNotCaught).
            if (_cmd[$ "catch"] == true) { ARI.legendary_fish_caught[_cmd.season] = true; }
            _val = { caught: ARI.legendary_fish_caught[_cmd.season] == true };
            break;
        case "textbox_next":
            // Advance the open textbox, answering a prompt with its first
            // option, as the game's own story tests do (StoryExecutor
            // play_out_textbox).
            var _tb = ANCHOR.get_menu(Menu.Textbox);
            _val = { open: _tb != undefined };
            if (_tb != undefined && _tb.state == TextboxState.Ask) {
                // A prompt: pick an answer as clicking it does.
                _tb.select_prompt_option(_cmd[$ "option"] ?? 0);
            } else if (_tb != undefined && (_tb.state == TextboxState.Say || _tb.state == TextboxState.Info)) {
                // As a click does (TextboxMenu's text think callback): first
                // finish the typing; advance only once per line and never
                // while the box is between states (`chain`). Interacting
                // past these let a scene close an already closed box
                // (TextboxMenu.gml:979, the Animal Festival judging).
                if (!_tb.text.is_resting()) {
                    _tb.text.counter = _tb.text.characters.count() - 1;
                    _tb.text.pause_timer = 0;
                    _tb.text.pause = false;
                } else if (!_tb.interacted && _tb.chain == undefined) {
                    _tb.driver.prompt_index_selected = _cmd[$ "option"] ?? 0;
                    _tb.interact();
                }
            }
            if (_tb != undefined) { _val.state = _tb.state; }
            break;
        case "grass_ground":
            GRID.node_terrain_ground_kind[GRID.node_index_for_cell(_cmd.x, _cmd.y)] = GroundKind.Grass;
            break;
        case "wedding_info":
            _val = { engaged: ARI.fiance() != undefined, date: ARI.wedding_date ?? -1, now: CALENDAR.time };
            break;
        case "wedding_tomorrow":
            // Engaged, with the wedding tomorrow morning (wake_up_sequence
            // plays it when CALENDAR.time == ARI.wedding_date).
            ARI.wedding_date = days(get_days(CALENDAR.time) + 1);
            _val = { date: ARI.wedding_date };
            break;
        case "give":
            // An item into this player's bag, without toasts or popups.
            _val = { given: ARI.give_item(string_to_item_id(_cmd.item), _cmd[$ "count"] ?? 1, false, false, false) };
            // `hold`: and into the hand.
            for (var _ghi = 0; _cmd[$ "hold"] == true && _ghi < ARI.inventory.slots.count(); _ghi++) {
                var _ghs = ARI.inventory.slots.get(_ghi);
                if (_ghs.item != undefined && _ghs.item.item_id == string_to_item_id(_cmd.item)) { ARI.held_item_index = _ghi; }
            }
            if (_cmd[$ "hold"] == true) { _val.held = ARI.held_item() != undefined; _val.slot = ARI.held_item_index; }
            break;
        case "bag_known":
            // Host: how many of an item the farmhands carry, as the ledger has it.
            _val = { n: 0 };
            var _bkl = mt_money_state().ledger;
            var _bkf = struct_get_names(_bkl);
            for (var _bki = 0; _bki < array_length(_bkf); _bki++) {
                var _bkb = _bkl[$ _bkf[_bki]][$ "bag"];
                if (_bkb == undefined) { continue; }
                var _bkv = Inventory(0);
                _bkv.deserialize(_bkb.inv);
                _val.n += _bkv.item_id_quantity(string_to_item_id(_cmd.item));
            }
            break;
        case "bag_unplaced":
            // The host's bag came, but was not put in place yet: an empty bag meanwhile.
            mt_bag_state().wait = mt_bag_pack();
            mt_bag_state().ok = false;
            for (var _bui = 0; _bui < ARI.inventory.size(); _bui++) { ARI.inventory.slot(_bui).drain(); }
            mt_bag_reset();
            break;
        case "same_game_again":
            // The first other player's game comes back under number 77, the old connection
            // not known to be gone.
            var _sga = mt_peer(__mt_rt().peer_ids[0]);
            mt_net_dispatch_system("join", { id: 77, name: _sga.name });
            mt_net_dispatch(77, { t: "hi", name: _sga.name, fh: _sga.fhkey, run: _cmd[$ "run"] ?? mt_money_state().peer_run[$ string(_sga.id)] });
            _val = { ids: __mt_rt().peer_ids, ready: struct_get_names(mt_night_state().ready) };
            break;
        case "bag_state":
            _val = mt_bag_state();
            break;
        case "diary":
            // Use the bedside diary of this home.
            // It lies on the table beside the bed.
            for (var _dii = 0; _dii < GRID.node_len; _dii++) {
                if (GRID.node_object_id[_dii] == undefined) { continue; }
                var _dig = GRID.node_parent[_dii][$ "child_grid"];
                for (var _dij = 0; _dig != undefined && _val == undefined && _dij < _dig.node_len; _dij++) {
                    if (_dig.node_object_id[_dij] == undefined || _dig.node_parent[_dij].prototype[$ "is_journal"] != true) { continue; }
                    interact(_dig.node_parent[_dij]);
                    _val = { found: true };
                }
            }
            break;
        case "xp":
            if (is_numeric(_cmd[$ "amount"])) { ARI.gain_xp(string_to_skill(_cmd.skill), _cmd.amount); }
            _val = { xp: ARI.skill_xp[string_to_skill(_cmd.skill)] };
            break;
        case "ranch_unlocks":
            // `forget`: this player has never had the coat `forget` of a chicken.
            if (is_string(_cmd[$ "forget"])) { ARI.animal_variant_unlocks[AnimalKind.Chicken].remove(_cmd.forget); }
            _val = { chicken: ARI.animal_variant_unlocks[AnimalKind.Chicken].keys(), coats: [] };
            var _rua = get_all_animals();
            for (var _rui = 0; _rui < _rua.count(); _rui++) { array_push(_val.coats, _rua.get(_rui).variant); }
            break;
        case "eggs_ready":
            // What is being hatched comes out tonight.
            var _erb = get_buildings();
            for (var _eri = 0; _eri < _erb.count(); _eri++) {
                if (_erb.get(_eri)[$ "stable"] == undefined) { continue; }
                var _erf = _erb.get(_eri).stable.incubating_fetuses;
                for (var _erk = 0; _erk < _erf.count(); _erk++) { _erf.get(_erk).days = 99; }
            }
            break;
        case "bag_count":
            _val = { n: 0 };
            for (var _bci = 0; _bci < ARI.inventory.slots.count(); _bci++) {
                var _bcs = ARI.inventory.slots.get(_bci);
                if (_bcs.item != undefined && _bcs.item.item_id == string_to_item_id(_cmd.item)) { _val.n += _bcs.count; }
            }
            break;
        case "bag_take":
            for (var _bti = 0; _bti < ARI.inventory.slots.count(); _bti++) {
                var _bts = ARI.inventory.slots.get(_bti);
                if (_bts.item != undefined && _bts.item.item_id == string_to_item_id(_cmd.item)) { ARI.inventory.slot(_bti).drain(); }
            }
            break;
        case "tidy":
            // Between two scenarios that share a session: nothing open, an empty bag,
            // well and rested, and none of the faults a scenario can switch on.
            for (var _tyi = ANCHOR.open_menus.count() - 1; _tyi >= 0; _tyi--) {
                var _tym = ANCHOR.open_menus.get(_tyi);
                if (_tym.type == Menu.Popup || _tym.data.pause != PauseStatus.EMPTY) { _tym.close(); }
            }
            for (var _tys = 0; _tys < ARI.inventory.slots.count(); _tys++) {
                if (ARI.inventory.slots.get(_tys).item != undefined) { ARI.inventory.slot(_tys).drain(); }
            }
            ARI.held_item_index = 0;
            ARI.set_health(ARI.get_max_health());
            ARI.set_stamina(ARI.get_max_stamina());
            if (instance_exists(obj_ari)) { obj_ari.god_mode = false; }
            var _tyk = struct_get_names(__mt_rt());
            for (var _tyn = 0; _tyn < array_length(_tyk); _tyn++) {
                if ((string_copy(_tyk[_tyn], 1, 4) == "dev_" && _tyk[_tyn] != "dev_no_step") || _tyk[_tyn] == "tick_errors") { struct_remove(__mt_rt(), _tyk[_tyn]); }
            }
            mt_sync_state().dev_corrupt = undefined;
            if (is_array(mt_sync_state()[$ "dev_held"])) { mt_dev_run({ cmd: "hold_world", on: false }); }
            break;
        case "bag_fill":
            // Something in every bag slot but `free` of them.
            for (var _bfi = 0; _bfi < 200; _bfi++) {
                var _bfe = 0;
                for (var _bfs = 0; _bfs < ARI.inventory.slots.count(); _bfs++) { if (ARI.inventory.slots.get(_bfs).item == undefined) { _bfe += 1; } }
                if (_bfe <= (_cmd[$ "free"] ?? 0)) { break; }
                ARI.give_item(ItemId.OreStone, 999, false, false, false);
            }
            _val = { free: _bfe };
            break;
        case "hurt":
            // The hurt state, as the game's scenes enter it (Std.gml).
            obj_ari.fsm.change_state(PlayerState.Hurt);
            _val = { ok: true };
            break;
        case "die":
            // Out of health, as the last hit does it.
            ARI.set_health(0);
            _val = { died: obj_ari.should_die() };
            break;
        case "health":
            if (_cmd[$ "stamina"] != undefined) { ARI.set_stamina(_cmd.stamina, true, true); }
            if (_cmd[$ "scroll"] != undefined) { ARI.has_protection_scroll = _cmd.scroll == true; }
            _val = { health: ARI.get_health(), max: ARI.get_max_health(), stamina: ARI.get_stamina(), scroll: ARI.has_protection_scroll == true,
                ending: ARI.end_of_day_status != undefined, home: is_home_location(CURRENT_LOCATION_ID), scene: MIST.is_running() && MIST.active_cutscene != undefined ? MIST.active_cutscene.id : "" };
            break;
        case "swim":
            // Into the nearest water cell (within 40 cells) and the swim state,
            // as landing a jump in water does (AriFsm.gml).
            var _wcx = obj_ari.x div 8;
            var _wcy = obj_ari.y div 8;
            var _wbest = undefined;
            var _wbd = 1000000;
            for (var _wy = max(0, _wcy - 40); _wy < min(GRID.dims.y, _wcy + 40); _wy++) {
                for (var _wx = max(0, _wcx - 40); _wx < min(GRID.dims.x, _wcx + 40); _wx++) {
                    if (GRID.node_terrain_kind[_wy * GRID.dims.x + _wx] != TerrainKind.Water) { continue; }
                    var _wd = sqr(_wx - _wcx) + sqr(_wy - _wcy);
                    if (_wd < _wbd) { _wbd = _wd; _wbest = [_wx, _wy]; }
                }
            }
            if (_wbest == undefined) { _val = { ok: false }; break; }
            obj_ari.x = _wbest[0] * 8 + 4;
            obj_ari.y = _wbest[1] * 8 + 4;
            obj_ari.fsm.change_state(PlayerState.Swim);
            _val = { ok: true, x: obj_ari.x, y: obj_ari.y };
            break;
        case "npc_heart_level":
            // This player's heart level with a townsperson, as the game sets it.
            var _hn = string_to_npc_id(_cmd.npc);
            NPCS[_hn].set_heart_level(_cmd.level);
            _val = { level: NPCS[_hn].heart_level() };
            break;
        case "inbox":
            // The letters in this player's mailbox.
            _val = { letters: [] };
            for (var _ib = 0; _ib < ARI.inbox.contents.count(); _ib++) { array_push(_val.letters, ARI.inbox.contents.get(_ib).name); }
            break;
        case "setting":
            // One of the game's own settings, as its Settings screen sets it.
            SETTINGS.set(_cmd.key, _cmd.value);
            _val = { value: SETTINGS.get(_cmd.key) };
            break;
        case "burn":
            // Fire on the tree at x, y: the call a fire's tarball makes each
            // frame it touches a tree (obj_damage_tarball.gml), up to `n` times
            // or until the tree is gone.
            var _bn = _cmd[$ "n"] ?? 5000;
            var _bi = 0;
            // x, y is the tree's root (its top left); a tree only takes hits on
            // the cells 2 to 3 right and down from it (Chop.gml).
            for (; _bi < _bn; _bi++) {
                var _bci = mt_sync_find_by_root(GRID, _cmd.x, _cmd.y);
                if (_bci == undefined || object_id_to_object_category(GRID.node_object_id[_bci]) != ObjectCategory.Tree) { break; }
                var _bd = new TangoDoppel();
                chop_node(GRID, _cmd.x + 2, _cmd.y + 2, ITEM_PROTOTYPES[ItemId.AxeMistril], 5, _bd, true);
                _bd.resolve();
            }
            _val = { calls: _bi };
            break;
        case "bin_send_modded":
            // As a game with an item mod the receivers lack: this room's
            // shipping bin, sent the normal way, with its first item renamed
            // to an id no game knows.
            var _mbn = mt_dev_bin();
            var _mbd = mt_sync_object_data(_mbn);
            var _mbiv = [];
            var _mbdone = false;
            for (var _mbi = 0; _mbi < array_length(_mbd.iv); _mbi++) {
                var _mbarr = is_array(_mbd.iv[_mbi]) ? _mbd.iv[_mbi] : _mbd.iv[_mbi].serialize();
                for (var _mbs = 0; _mbs < array_length(_mbarr) && !_mbdone; _mbs++) {
                    if (is_struct(_mbarr[_mbs][$ "item"])) { _mbarr[_mbs].item.item_id = "mt_test_modded_item"; _mbdone = true; }
                }
                array_push(_mbiv, _mbarr);
            }
            mt_sync_publish({ t: "wo", g: mt_sync_grid_ref(GRID), x: _mbn.top_left_x, y: _mbn.top_left_y, o: _mbd.o, iv: _mbiv });
            _val = { renamed: _mbdone };
            break;
        case "unknown_kept":
            // The unknown item ids this game keeps to send back (mt_sync_keep_unknown).
            _val = { text: json_stringify(mt_sync_state()[$ "unknown"] ?? {}) };
            break;
        case "bin_items":
            // The item names in this room's shipping bin.
            var _bin_inv = mt_dev_bin().inventory;
            _val = { items: [] };
            for (var _bii = 0; _bii < _bin_inv.slots.count(); _bii++) {
                var _bis = _bin_inv.slots.get(_bii);
                if (_bis.item != undefined) { array_push(_val.items, item_id_to_string(_bis.item.item_id)); }
            }
            break;
        case "perk":
            // Give this player a perk by name (`close_bond`), as choosing it
            // at Caldarus' statue does (Ari.gml acquire_perk).
            ARI.acquire_perk(string_to_perk(_cmd.name));
            _val = { active: ARI.perk_active(string_to_perk(_cmd.name)) };
            break;
        case "animal_ready":
            // Every animal grown, fed, petted and due to produce tonight (as
            // weeks of care would leave it).
            var _ar = get_all_animals();
            for (var _ri = 0; _ri < _ar.count(); _ri++) {
                var _ra = _ar.get(_ri);
                _ra.days_old = max(_ra.days_old, _ra.prototype.breeding.days_until_adult);
                _ra.has_eaten = true;
                _ra.has_been_pat = true;
                _ra.production_days = 99;
            }
            _val = { count: _ar.count() };
            break;
        case "daycare_send":
            // X43: the first animal in a coop goes to the daycare the game's way
            // (DaycareMenu: stable.deregister, DAYCARE.push).
            var _dca = get_all_animals();
            if (_dca.count() == 0) { throw "daycare_send: no animal in a coop"; }
            var _dan = is_numeric(_cmd[$ "idx"]) ? find_animal(_cmd.idx, true) : _dca.get(0);
            _dan.stable.deregister(_dan);
            DAYCARE.push(_dan);
            if (_cmd[$ "announce"] == true) { mt_progress_daycare_scan(); }
            _val = { daycare: DAYCARE.count(), coops: get_all_animals().count() };
            break;
        case "daycare_back":
            // X43: the first daycare animal goes back to the first building with
            // room, the game's way (DaycareMenu: stable.register, DAYCARE.remove).
            if (DAYCARE.count() == 0) { throw "daycare_back: the daycare is empty"; }
            var _dbn = DAYCARE.get(0);
            var _dbl = get_buildings();
            var _dbs = undefined;
            for (var _dbi = 0; _dbi < _dbl.count() && _dbs == undefined; _dbi++) {
                var _dbb = _dbl.get(_dbi);
                if (_dbb[$ "stable"] != undefined && _dbb.stable.availability() > 0) { _dbs = _dbb.stable; }
            }
            if (_dbs == undefined) { throw "daycare_back: no building with room"; }
            _dbs.register(_dbn);
            DAYCARE.remove(DAYCARE.find_lazy(_dbn));
            _val = { daycare: DAYCARE.count(), coops: get_all_animals().count() };
            break;
        case "animal_move":
            // X46: the first coop animal moves to another building with room,
            // as the game's FarmBuildingSelection does (deregister, register).
            var _mvl = get_all_animals();
            if (_mvl.count() == 0) { throw "animal_move: no animal"; }
            var _mva = is_numeric(_cmd[$ "idx"]) ? find_animal(_cmd.idx, true) : _mvl.get(0);
            var _mvb = get_buildings();
            var _mvs = undefined;
            for (var _mvi = 0; _mvi < _mvb.count() && _mvs == undefined; _mvi++) {
                var _mvbb = _mvb.get(_mvi);
                if (_mvbb[$ "stable"] != undefined && _mvbb.stable != _mva.stable && _mvbb.stable.availability() > 0) { _mvs = _mvbb.stable; }
            }
            if (_mvs == undefined) { throw "animal_move: no other building with room"; }
            _mva.stable.deregister(_mva);
            _mvs.register(_mva);
            if (_cmd[$ "announce"] == true) { mt_progress_daycare_scan(); }
            _val = { idx: _mva.idx, to: _mvs.building.dyn_index };
            break;
        case "animals_out":
            // `go`: "out" lets every animal out as the Big Bell does
            // (obj_farm_bell send_out_the_animals: onto the farm by its
            // building), "in" sends them to their stalls (send_in_the_animals);
            // without it, only report. `outside`: how many are not home.
            var _aol = get_all_animals();
            var _aout = 0;
            for (var _aoi = 0; _aoi < _aol.count(); _aoi++) {
                var _aoa = _aol.get(_aoi);
                if (_cmd[$ "go"] == "out" && _aoa.is_home()) {
                    _aoa.location_position = new LocationPosition(LocationId.Farm,
                        Vec2(building_send_animal_in_x(_aoa.stable.building), building_send_animal_in_y(_aoa.stable.building)));
                } else if (_cmd[$ "go"] == "in" && !_aoa.is_home()) {
                    _aoa.send_to_stall_point();
                }
                if (!_aoa.is_home()) { _aout += 1; }
            }
            _val = { count: _aol.count(), outside: _aout };
            break;
        case "animal_where":
            var _wa = find_animal(_cmd.idx, true);
            _val = { where: _wa == undefined ? undefined : (DAYCARE.find_lazy(_wa) != undefined ? -1 : _wa.stable.building.dyn_index) };
            break;
        case "daycare_count":
            var _dcl = get_all_animals();
            _val = { daycare: DAYCARE.count(), coops: _dcl.count(), first: _dcl.count() > 0 ? _dcl.get(0).idx : undefined };
            break;
        case "coops":
            // The interiors (dyn_index) of every small coop on the farm (X62).
            var _cf = GRIDS[LocationId.Farm];
            var _dyns = [];
            for (var _ci = 0; _ci < _cf.node_len; _ci++) {
                var _cn = _cf.node_parent[_ci];
                if (_cf.node_object_id[_ci] == ObjectId.SmallCoop && _cn.top_left_x + _cn.top_left_y * _cf.dims.x == _ci) { array_push(_dyns, _cn[$ "dyn_index"]); }
            }
            _val = { dyns: _dyns, here: GRID == undefined ? undefined : GRID.dyn_index };
            break;
        case "site_place":
            // X55: a small coop's construction site on the farm with its materials in the
            // box, as a player's blueprint and a full box would leave it (not the building).
            _val = mt_dev_site_place();
            break;
        case "site_state":
            // The farm's construction sites (turn-in boxes with a blueprint), whether the
            // box is full, and how many finished buildings of the kind there are.
            _val = mt_dev_site_state();
            break;
        case "build_press":
            // X55: "Build" on the farm's construction site table, through the interact override.
            var _bt = undefined;
            var _bfg = GRIDS[LocationId.Farm];
            for (var _bti = 0; _bti < _bfg.node_len && _bt == undefined; _bti++) {
                if (_bfg.node_object_id[_bti] == ObjectId.StableCraftingTable) { _bt = _bfg.node_parent[_bti]; }
            }
            if (_bt == undefined) { _val = { found: false }; break; }
            _val = { found: true, vetoed: mt_night_on_interact(_bt) == true, asked: mt_progress_state()[$ "build_asked"] ?? 0 };
            break;
        case "build_ask":
            // Y1: a Build request for the farm's small coop blueprint at x, y, as a guest sends it.
            mt_send(MT_TO_HOST, { t: "bq", g: mt_sync_grid_ref(GRIDS[LocationId.Farm]), b: mt_dev_site_proto().bp, x: _cmd.x, y: _cmd.y });
            break;
        case "build_status":
            _val = { asked: mt_progress_state()[$ "build_asked"] ?? 0, refused: mt_progress_state()[$ "build_refused"] ?? 0, reason: mt_progress_state()[$ "build_reason"] };
            break;
        case "building_remove":
            // The host's "Remove building" without the popup: the first small coop on the
            // farm, its chests drained as the sign does, then erased (X54).
            var _bf = GRIDS[LocationId.Farm];
            var _bnode = undefined;
            for (var _bi = 0; _bi < _bf.node_len && _bnode == undefined; _bi++) {
                var _bn2 = _bf.node_parent[_bi];
                if (_bf.node_object_id[_bi] == ObjectId.SmallCoop && _bn2.top_left_x + _bn2.top_left_y * _bf.dims.x == _bi) { _bnode = _bn2; }
            }
            if (_bnode == undefined) { throw "no coop on the farm"; }
            var _bdg = DYNAMIC_GRIDS.get(_bnode.dyn_index);
            for (var _bx2 = 0; _bx2 < _bdg.dims.x; _bx2++) {
                for (var _by2 = 0; _by2 < _bdg.dims.y; _by2++) {
                    var _bp2 = _bdg.node_parent[_bdg.node_index_for_cell(_bx2, _by2)];
                    if (_bp2 != undefined && _bp2[$ "inventory"] != undefined && _bp2.top_left_x == _bx2 && _bp2.top_left_y == _by2) {
                        for (var _bj = 0; _bj < _bp2.inventory.size(); _bj++) {
                            var _bsl = _bp2.inventory.slot(_bj);
                            if (_bsl.item != undefined) { drop_item_stack(_bnode.top_left_x * 8 + 16, _bnode.top_left_y * 8 + 16, _bsl.drain()); }
                        }
                    }
                }
            }
            erase_object_node_by_parent(_bf, _bnode);
            global.__buildings = undefined;
            break;
        case "goto_dyn":
            goto_dynamic_location(_cmd.dyn, true);
            break;
        case "twin_chest":
            // A chest on the first free cell of this room, away from the player.
            var _px = floor(obj_ari.x / MT_CELL);
            var _py = floor(obj_ari.y / MT_CELL);
            var _put = undefined;
            for (var _ty = 2; _ty < GRID.dims.y - 2 && _put == undefined; _ty++) {
                for (var _tx = 2; _tx < GRID.dims.x - 2 && _put == undefined; _tx++) {
                    if (abs(_tx - _px) < 3 && abs(_ty - _py) < 3) { continue; }
                    if (GRID.node_object_id[GRID.node_index_for_cell(_tx, _ty)] != undefined) { continue; }
                    GRID.write_node(_tx, _ty, string_to_object_id("basic_wood_chest_light"));
                    if (GRID.node_object_id[GRID.node_index_for_cell(_tx, _ty)] != undefined) { _put = [_tx, _ty]; }
                }
            }
            if (_put == undefined) { throw "no free cell for a chest"; }
            _val = { x: _put[0], y: _put[1], dyn: GRID.dyn_index };
            break;
        case "craft_turnips":
            // Pay a recipe of `count` turnips the way the crafting menu does:
            // the bag first, then every chest used in crafting.
            var _crc = { type: RecipeComponentType.Item, item_id: ItemId.Turnip, count: _cmd[$ "count"] ?? 1 };
            var _crl = List();
            _crl.push(_crc);
            var _cra = maximum_fulfillment_for_component(_crc, true);
            var _crok = can_fulfill_costs(_crl, ItemId.Turnip, 1, undefined, true);
            if (_crok) { pay_component_costs(_crl, ItemId.Turnip, 1, undefined); }
            _val = { ok: _crok, available: _cra };
            break;
        case "chest_count":
            // Turnips in the chest rooted at x, y of the current room.
            var _cci = mt_sync_find_by_root(GRID, _cmd.x, _cmd.y);
            var _ccn = undefined;
            if (_cci != undefined && GRID.node_parent[_cci][$ "inventory"] != undefined) {
                _ccn = GRID.node_parent[_cci].inventory.item_id_quantity(ItemId.Turnip);
            }
            _val = { count: _ccn };
            break;
        case "essence_put":
            // An essence stone into the machine rooted at x, y of this room
            // (a water sprite statue), as Interact.gml charges one: supply =
            // the stone's essence_charge.
            var _eci = mt_sync_find_by_root(GRID, _cmd.x, _cmd.y);
            if (_eci == undefined) { throw "no machine at " + string(_cmd.x) + "," + string(_cmd.y); }
            GRID.node_parent[_eci].essence_supply = ITEM_PROTOTYPES[string_to_item_id(_cmd[$ "item"] ?? "essence_stone_tiny")].essence_charge;
            break;
        case "essence_get":
            // A farm machine's essence charge, also while no room is loaded.
            var _egg = GRIDS[LocationId.Farm];
            var _egi = mt_sync_find_by_root(_egg, _cmd.x, _cmd.y);
            _val = { supply: _egi == undefined ? -1 : (_egg.node_parent[_egi][$ "essence_supply"] ?? 0) };
            break;
        case "ocarina_place":
            // The Animal Sprite Statue on its base in this large coop or barn
            // (the base is built in; the statue goes on its child grid), with
            // `essence` charges in it.
            var _ob = undefined;
            for (var _oi2 = 0; _oi2 < GRID.node_len && _ob == undefined; _oi2++) {
                if (GRID.node_object_id[_oi2] == ObjectId.OcarinaSpriteStatueBase) { _ob = GRID.node_parent[_oi2]; }
            }
            if (_ob == undefined || _ob[$ "child_grid"] == undefined) { throw "no statue base here"; }
            var _os = _ob.child_grid.write_node(0, 0, ObjectId.OcarinaSpriteStatue);
            if (_os == undefined) { throw "the statue did not go on its base"; }
            _os.essence_supply = _cmd[$ "essence"] ?? 0;
            _val = { x: _ob.top_left_x, y: _ob.top_left_y };
            break;
        case "feeder_place":
            // The auto feeder on its platform in this large coop or barn, with
            // `count` of `item` (grass seed) in its stock.
            var _fpb = undefined;
            for (var _fpi = 0; _fpi < GRID.node_len && _fpb == undefined; _fpi++) {
                if (GRID.node_object_id[_fpi] == ObjectId.AutoFeederPlatform) { _fpb = GRID.node_parent[_fpi]; }
            }
            if (_fpb == undefined || _fpb[$ "child_grid"] == undefined) { throw "no feeder platform here"; }
            // Stand beside it, as a player filling it does (`walk_only`: only
            // that, so the sync scan sees the empty platform first).
            obj_ari.x = (_fpb.top_left_x + 1) * MT_CELL;
            obj_ari.y = (_fpb.top_left_y + 4) * MT_CELL;
            if (_cmd[$ "walk_only"] == true) { _val = { stock: -1 }; break; }
            var _fpn = undefined;
            for (var _fpy = 0; _fpy < _fpb.child_grid.dims.y && _fpn == undefined; _fpy++) {
                for (var _fpx = 0; _fpx < _fpb.child_grid.dims.x && _fpn == undefined; _fpx++) {
                    _fpn = _fpb.child_grid.write_node(_fpx, _fpy, ObjectId.AutoFeeder);
                }
            }
            if (_fpn == undefined) { throw "the feeder did not go on its platform"; }
            _fpn.inventory.add(string_to_item_id(_cmd[$ "item"] ?? "grass_seed"), _cmd[$ "count"] ?? 1);
            _val = { stock: _fpn.inventory.total_items() };
            break;
        case "trough":
            // What lies in the trough of building `dyn` (item names, "" = free). `put`: this
            // player puts that item into its first free place; `empty`: nothing in it.
            var _tst = mt_ranch_stable(_cmd.dyn);
            if (_tst == undefined) { throw "no such stable"; }
            var _tiv = _tst.building.prototype.double_manger ? [_tst.left_inventory, _tst.right_inventory] : [_tst.inventory];
            var _tput = _cmd[$ "put"];
            _val = { l: [] };
            for (var _ti = 0; _ti < array_length(_tiv); _ti++) {
                for (var _tj = 0; _tj < array_length(_tiv[_ti]); _tj++) {
                    if (_cmd[$ "empty"] == true) { _tiv[_ti][_tj] = undefined; }
                    if (_tput != undefined && _tiv[_ti][_tj] == undefined) { _tiv[_ti][_tj] = new LiveItem(string_to_item_id(_tput)); _tput = undefined; }
                    array_push(_val.l, _tiv[_ti][_tj] == undefined ? "" : item_id_to_string(_tiv[_ti][_tj].item_id));
                }
            }
            break;
        case "animal_dress":
            // The animal's name and what it wears; `name`, `wear` (a number in its kind's list) set them.
            var _adr = find_animal(_cmd.idx);
            var _adk = _adr.prototype.cosmetics.keys();
            if (_cmd[$ "name"] != undefined) { _adr.name = _cmd.name; }
            if (_cmd[$ "wear"] != undefined) { _adr.cosmetic = _adk[_cmd.wear]; }
            _val = { name: _adr.name, wear: _adr.cosmetic ?? "", can: _adk };
            break;
        case "shop_menu":
            // `open`: the game's window to "sell" animals or for the "daycare". Which windows are open.
            if (_cmd[$ "open"] != undefined) { ANCHOR.spawn_menu(_cmd.open == "sell" ? Menu.SellAnimals : Menu.Daycare); }
            _val = { sell: ANCHOR.get_menu(Menu.SellAnimals) != undefined, daycare: ANCHOR.get_menu(Menu.Daycare) != undefined, storage: ANCHOR.get_menu(Menu.Storage) != undefined };
            break;
        case "quest_letter":
            // A letter read late starts its quest (InboxMenu), which the farm may have long had.
            QUEST_LOG.start(_cmd.id);
            break;
        case "quest_hand_in":
            // `open`: the hand-in window opens and keeps the quest. Without: its button is pressed.
            var _qhs = mt_story_state();
            if (_cmd[$ "open"] == true) { _qhs.dev_window = QUEST_LOG.active.get(_cmd.id); break; }
            _val = { failed: "" };
            try { _qhs.dev_window.handle_progress_output(_qhs.dev_window.progress()); } catch (_eqh) { _val.failed = string(_eqh); }
            break;
        case "board_menu":
            // The request board's window: `open` true or false.
            if (_cmd.open == true) { spawn_request_board_menu(); }
            else { for (var _bmi = ANCHOR.open_menus.count() - 1; _bmi >= 0; _bmi--) { if (_bmi < ANCHOR.open_menus.count() && ANCHOR.open_menus.get(_bmi).data.pause != PauseStatus.EMPTY) { ANCHOR.open_menus.get(_bmi).close(); } } }
            _val = { open: ANCHOR.get_menu(Menu.QuestLog) != undefined };
            break;
        case "story_late":
            // `hold` true: as while the farm is still loading; false: it has loaded.
            var _slt = mt_story_state();
            _slt.ready = false;
            _slt.waiting = _cmd.hold == true ? undefined : { q: {}, sc: [], e: global.__story_enabled ? 1 : 0, r: mt_story_rank_shared() ? 1 : 0 };
            break;
        case "recipes":
            _val = {};
            for (var _rcn = 0; _rcn < array_length(_cmd.items); _rcn++) { _val[$ _cmd.items[_rcn]] = ARI.recipe_unlocks[string_to_item_id(_cmd.items[_rcn])] == true; }
            break;
        case "feeder_get":
            // Building interior `dyn`: the feeder's stock (-1: none) and how
            // many trough slots of its building hold feed.
            var _fdg = DYNAMIC_GRIDS.get(_cmd.dyn);
            var _fds = (_fdg == undefined || _fdg.auto_feeder == undefined) ? -1 : _fdg.auto_feeder.inventory.total_items();
            var _fdt = 0;
            var _ffg = GRIDS[LocationId.Farm];
            for (var _ffi = 0; _ffi < _ffg.node_len; _ffi++) {
                var _ffn = _ffg.node_parent[_ffi];
                if (_ffn == undefined || _ffn[$ "dyn_index"] != _cmd.dyn || _ffn[$ "stable"] == undefined) { continue; }
                var _fst = _ffn.stable;
                var _fins = [_fst[$ "inventory"], _fst[$ "left_inventory"], _fst[$ "right_inventory"]];
                for (var _fk = 0; _fk < 3; _fk++) {
                    if (!is_array(_fins[_fk])) { continue; }
                    for (var _fj = 0; _fj < array_length(_fins[_fk]); _fj++) { if (_fins[_fk][_fj] != undefined) { _fdt += 1; } }
                }
                break;
            }
            _val = { stock: _fds, trough: _fdt };
            break;
        case "ocarina_get":
            // The statue's charge in building interior `dyn` (-1: no statue).
            var _odg = DYNAMIC_GRIDS.get(_cmd.dyn);
            _val = { supply: (_odg == undefined || _odg.ocarina == undefined) ? -1 : _odg.ocarina.essence_supply };
            break;
        case "board":
            // This player's request board (quest keys); `accept`: take the
            // first one, as the board does (quest started, off the board).
            _val = { board: REQUEST_BOARD == undefined ? [] : REQUEST_BOARD.to_array(), took: "" };
            if (_cmd[$ "accept"] == true && array_length(_val.board) > 0) {
                var _bk = _val.board[0];
                QUEST_LOG.start(_bk);
                REQUEST_BOARD.retain(method({ k: _bk }, function(_v) { return _v != k; }));
                _val.took = _bk;
                _val.board = REQUEST_BOARD.to_array();
            }
            break;
        case "mine_chest":
            // A mine treasure chest at x, y of this floor. `put` writes a
            // wooden one there; `open` starts its opening animation as the
            // player's interact does (Breakables.gml: when it ends the chest
            // is open and drops its ore). Returns whether it is open.
            // `put` searches outward from x, y for a free spot; the answer
            // has the spot used.
            var _mcx = _cmd.x;
            var _mcy = _cmd.y;
            if (_cmd[$ "put"] == true) {
                var _mcput = false;
                for (var _mr = 0; _mr < 12 && !_mcput; _mr++) {
                    for (var _mdx = -_mr; _mdx <= _mr && !_mcput; _mdx++) {
                        for (var _mdy = -_mr; _mdy <= _mr && !_mcput; _mdy++) {
                            if (GRID.write_node(_cmd.x + _mdx, _cmd.y + _mdy, ObjectId.TreasureChestWood) != undefined) {
                                // Breakables snap to even cells (Grid.gml write_node).
                                _mcx = ((_cmd.x + _mdx) div 2) * 2; _mcy = ((_cmd.y + _mdy) div 2) * 2; _mcput = true;
                            }
                        }
                    }
                }
            }
            var _mci = mt_sync_find_by_root(GRID, _mcx, _mcy);
            var _mcn = _mci == undefined ? undefined : GRID.node_parent[_mci];
            if (_mcn != undefined && _cmd[$ "open"] == true && _mcn[$ "is_open"] == false) {
                _mcn.renderer.set_sprite(_mcn.prototype.chest.opening_sprite);
                _mcn.renderer.image_index = 0;
                _mcn.renderer.image_speed = 1;
            }
            _val = { x: _mcx, y: _mcy, drawn_open: _mcn != undefined && _mcn.prototype[$ "chest"] != undefined && _mcn[$ "renderer"] != undefined && _mcn.renderer.sprite_index == _mcn.prototype.chest.open_sprite,
                object: _mcn == undefined ? "" : object_id_to_string(GRID.node_object_id[_mci]), open: _mcn == undefined ? false : (_mcn[$ "is_open"] == true) };
            break;
        case "object_at":
            // The object rooted at x, y of this room ("" when none).
            var _oai = mt_sync_find_by_root(GRID, _cmd.x, _cmd.y);
            _val = { object: _oai == undefined ? "" : object_id_to_string(GRID.node_object_id[_oai]) };
            break;
        case "bomb_at":
            // A Clod Bomb thrown onto cell x, y, as AriFsm's throw makes one
            // (obj_player_bomb; it explodes after 120 frames and breaks grid
            // objects within 32 px).
            var _bx = _cmd.x * MT_CELL + 8;
            var _by = _cmd.y * MT_CELL + 8;
            var _bomb = instance_create_layer(_bx, _by, "Instances", obj_player_bomb);
            _bomb.final_x = _bx;
            _bomb.final_y = _by;
            _bomb.draw_z_offset = 0;
            _bomb.final_draw_z_offset = 0;
            _bomb.start_z = 8;
            _bomb.z = -8;
            _bomb.move_draw_z = true;
            _bomb.start_small = false;
            _bomb.thrown_by_ari = true;
            var _bl = List();
            _bl.push(new LiveItem(ItemId.Bomb));
            _bomb.setup(_bl);
            _bomb.started_in_collision = false;
            _val = { x: _bx, y: _by };
            break;
        case "factory_get":
            // An apiary's or terrarium's request (the item it asks for) at x, y of this room.
            var _fgi = mt_sync_find_by_root(GRID, _cmd.x, _cmd.y);
            var _fgn = _fgi == undefined ? undefined : GRID.node_parent[_fgi];
            _val = { request: (_fgn == undefined || _fgn[$ "production_request"] == undefined) ? "" : item_id_to_string(_fgn.production_request) };
            break;
        case "use":
            // The object rooted at x, y of this room, as a player uses it:
            // `ready` is the game's can_interact; `go` calls its interact.
            var _uni = mt_sync_find_by_root(GRID, _cmd.x, _cmd.y);
            if (_uni == undefined) { throw "nothing rooted here"; }
            var _unn = GRID.node_parent[_uni];
            var _uok = false;
            if (_cmd[$ "go"] == true) { _uok = interact(_unn) != false; }
            _val = { object: object_id_to_string(_unn.object_id), ready: can_interact(_unn), used: _uok };
            break;
        case "tesserae":
            // The Tesserae Tree rooted at x, y of this room: `grow` makes it
            // ready (day_count 3, as three new days would); `shake` uses it
            // through the game's own interact (Interact.gml: 10 coins drop,
            // the count goes back to 0).
            var _tti = mt_sync_find_by_root(GRID, _cmd.x, _cmd.y);
            if (_tti == undefined) { throw "no tree here"; }
            var _ttn = GRID.node_parent[_tti];
            if (_cmd[$ "grow"] == true) { _ttn.day_count = 3; }
            // `lose`: the host's next answer is lost with the connection.
            if (_cmd[$ "lose"] != undefined) { __mt_rt().dev_lose_tree = _cmd.lose; }
            var _tts = false;
            if (_cmd[$ "shake"] == true) { _tts = interact(_ttn) != false; }
            // `leave`: the answer comes when this player has just walked out.
            if (_cmd[$ "leave"] == true) { mt_items_state().tree_node = undefined; }
            _val = { day: _ttn[$ "day_count"] ?? -1, ready: can_interact(_ttn), shook: _tts };
            break;
        case "factory_ready":
            // The factory's request as new_day sets it once it has produced:
            // the first request item, reward tier 0.
            var _fri = mt_sync_find_by_root(GRID, _cmd.x, _cmd.y);
            var _frn = GRID.node_parent[_fri];
            _frn.production_request = _frn.prototype.factory.request_data[0].item_id;
            _frn.production_tier = 0;
            _frn.day_count = 0;
            _val = { request: item_id_to_string(_frn.production_request) };
            break;
        case "factory_give":
            // Give the factory what it asks for, as its "give item" interaction
            // does (Furniture.gml): the reward drops beside it, the request clears.
            var _fvi = mt_sync_find_by_root(GRID, _cmd.x, _cmd.y);
            var _fvn = GRID.node_parent[_fvi];
            if (_fvn.production_request == undefined) { _val = { given: false }; break; }
            var _fva = _fvn.prototype.factory.rewards_map[_fvn.production_tier];
            drop_item(_fva[0], _fvn.renderer.x, _fvn.renderer.y);
            _fvn.production_request = undefined;
            _fvn.day_count = 0;
            _val = { given: true, reward: item_id_to_string(_fva[0]) };
            break;
        case "plant":
            // A seed on tilled soil of this room, the game's plant_seed.
            _val = { planted: plant_seed(GRID, _cmd.x, _cmd.y, string_to_object_id(_cmd[$ "crop"] ?? "turnip")) };
            break;
        case "crop_get":
            // The farm crop at x, y: days grown and stage (-1 if none).
            var _cgg = GRIDS[LocationId.Farm];
            var _cgi = mt_sync_find_by_root(_cgg, _cmd.x, _cmd.y);
            _val = _cgi == undefined ? { days: -1, stage: -1 }
                : { days: _cgg.node_parent[_cgi][$ "day_count"] ?? -1, stage: _cgg.node_parent[_cgi][$ "stage"] ?? -1 };
            break;
        case "expand_farm":
            // As buying the expansion from Ryis does (obj_ryis_store).
            expand_farm();
            break;
        case "expansion":
            // Is the farm expanded here, and how many of the expansion's
            // entry cells still block walking?
            var _eg = GRIDS[LocationId.Farm];
            var _ecells = fiddle_get("misc/farm_expansion_collision_points");
            var _eblocked = 0;
            for (var _ei = 0; _ei < array_length(_ecells); _ei++) {
                if (_eg.node_collideable[_eg.node_index_for_cell(_ecells[_ei][0], _ecells[_ei][1])] == true) { _eblocked += 1; }
            }
            _val = { expanded: FARM_EXPANDED == true, blocked: _eblocked, cells: array_length(_ecells) };
            break;
        case "place_free":
            // Any object on the first free spot of this room away from the
            // player, as placing it would (apiaries, terrariums, machines).
            // At least 10 cells (80 px) away: the game pulls loose items
            // toward the player from 50 px, and a reward dropped closer was
            // sometimes picked up before a scenario could count it.
            var _fpx = floor(obj_ari.x / MT_CELL);
            var _fpy = floor(obj_ari.y / MT_CELL);
            var _foid = string_to_object_id(_cmd.object);
            var _fput = undefined;
            for (var _fy = _fpy - 20; _fy < _fpy + 20 && _fput == undefined; _fy += 2) {
                for (var _fx = _fpx - 20; _fx < _fpx + 20 && _fput == undefined; _fx += 2) {
                    if (_fx < 4 || _fy < 4 || _fx > GRID.dims.x - 8 || _fy > GRID.dims.y - 8) { continue; }
                    if (abs(_fx - _fpx) < 10 && abs(_fy - _fpy) < 10) { continue; }
                    var _free = true;
                    for (var _ox = 0; _ox < 6 && _free; _ox++) { for (var _oy = 0; _oy < 4 && _free; _oy++) {
                        if (GRID.node_object_id[GRID.node_index_for_cell(_fx + _ox, _fy + _oy)] != undefined) { _free = false; }
                    } }
                    if (!_free) { continue; }
                    GRID.write_node(_fx, _fy, _foid);
                    if (GRID.node_object_id[GRID.node_index_for_cell(_fx, _fy)] == _foid) { _fput = [_fx, _fy]; }
                }
            }
            if (_fput == undefined) { throw "no free spot for " + string(_cmd.object); }
            _val = { x: _fput[0], y: _fput[1] };
            break;
        case "fire_time":
            if (_cmd[$ "set"] != undefined) { ARI.fire_breath_time = _cmd.set; }
            _val = { t: ARI.fire_breath_time, body: ARI.fire_body_alpha };
            break;
        case "ghost_cast":
            // The first other player's copy here casts, waits on the last frame, and
            // stands again, as its poses would have it: does it loop then?
            var _gcn = instance_exists(obj_mt_player) ? instance_find(obj_mt_player, 0) : undefined;
            _val = { found: _gcn != undefined && _gcn.mt_sample != undefined };
            if (_val.found) {
                var _gcs = json_parse(json_stringify(_gcn.mt_sample));
                _gcs.a = AnimationName.FishCast; _gcs.f = 0; _gcs.ah = 1;
                mt_ghost_set_pose(_gcn, _gcs);
                _val.cast_holds = _gcn.par.slots[AnimationSlot.BaseArmLeft].base.end_behavior == PlayerAnimationEndBehavior.HoldLastFrame;
                _gcs = json_parse(json_stringify(_gcs));
                _gcs.a = AnimationName.Idle;
                struct_remove(_gcs, "ah");
                mt_ghost_set_pose(_gcn, _gcs);
                _val.idle_loops = _gcn.par.slots[AnimationSlot.BaseArmLeft].base.end_behavior == PlayerAnimationEndBehavior.Loop;
                _val.shadow = _gcn.shadow_caster != undefined && _gcn.shadow_caster.animation != undefined;
            }
            break;
        case "fake_bobber":
            // Send a bobber at x, y in the pose (no cast); without x: stop sending it.
            __mt_rt().dev_bobber = (_cmd[$ "x"] == undefined) ? undefined : { x: _cmd.x, y: _cmd.y };
            break;
        case "photo_make":
            // A date photo with a made-up picture (enough to test the sync), in this game's list only.
            array_push(DATE_PHOTOS, { photo: string(_cmd.photo), photo_decompressed: undefined, npc: _cmd[$ "npc"] ?? 0, timestamp: CALENDAR.time, date: _cmd[$ "date"] ?? 0 });
            _val = { index: array_length(DATE_PHOTOS) - 1 };
            break;
        case "photo_drop":
            // A date photo card on the ground a little to the right, showing entry `index` of this game's list.
            var _pc = new LiveItem(string_to_item_id("date_photo_beach"));
            _pc.date_photo = _cmd.index;
            drop_item([_pc], obj_ari.x + 220, obj_ari.y);
            break;
        case "photo_items":
            // The pictures of the date photo cards lying in this room, by this game's own list.
            var _pl = [];
            with (obj_item) {
                for (var _pj = 0; _pj < self.items.count(); _pj++) {
                    var _pidx = self.items.get(_pj).date_photo;
                    if (is_numeric(_pidx) && _pidx >= 0 && _pidx < array_length(DATE_PHOTOS)) { array_push(_pl, DATE_PHOTOS[_pidx].photo); }
                }
            }
            _val = { photos: _pl };
            break;
        case "photo_chest_put":
            // A date photo card (entry `index` of this game's list) into the chest at x, y.
            var _cpc = new LiveItem(string_to_item_id("date_photo_beach"));
            _cpc.date_photo = _cmd.index;
            GRID.node_parent[mt_dev_object_cell(_cmd.x, _cmd.y)].inventory.add(_cpc, 1);
            break;
        case "photo_chest_get":
            // The pictures of the date photo cards in the chest at x, y, by this game's own list.
            var _cgl = [];
            var _cgs = GRID.node_parent[mt_dev_object_cell(_cmd.x, _cmd.y)].inventory.slots;
            for (var _cgk = 0; _cgk < _cgs.count(); _cgk++) {
                var _cgi = _cgs.get(_cgk).item;
                var _cgx = (_cgi == undefined) ? undefined : _cgi[$ "date_photo"];
                if (is_numeric(_cgx) && _cgx >= 0 && _cgx < array_length(DATE_PHOTOS)) { array_push(_cgl, DATE_PHOTOS[_cgx].photo); }
            }
            _val = { photos: _cgl };
            break;
        case "photo_hang":
            // Point the photo object at x, y at an entry of this game's list.
            GRID.node_parent[mt_dev_object_cell(_cmd.x, _cmd.y)].date_photo = _cmd.index;
            break;
        case "photo_at":
            // The picture the photo object at x, y shows in this game ("" if none).
            var _pn = GRID.node_parent[mt_dev_object_cell(_cmd.x, _cmd.y)];
            var _pi = _pn[$ "date_photo"];
            _val = { photo: (is_numeric(_pi) && _pi >= 0 && _pi < array_length(DATE_PHOTOS)) ? DATE_PHOTOS[_pi].photo : "", index: _pi };
            break;
        case "twin_add":
            GRID.node_parent[mt_dev_object_cell(_cmd.x, _cmd.y)].inventory.add(ItemId.Turnip, _cmd[$ "count"] ?? 1);
            break;
        case "twin_count":
            // Turnips in the chest at x, y of interior dyn (any room).
            var _tg = DYNAMIC_GRIDS.get(_cmd.dyn);
            var _ti = _tg.node_index_for_cell(_cmd.x, _cmd.y);
            var _tc = undefined;
            if (_tg.node_object_id[_ti] != undefined && _tg.node_parent[_ti][$ "inventory"] != undefined) {
                _tc = 0;
                var _tsl = _tg.node_parent[_ti].inventory.slots;
                for (var _tk = 0; _tk < _tsl.count(); _tk++) {
                    var _tsv = _tsl.get(_tk);
                    if (_tsv.item != undefined) { _tc += _tsv.count; }
                }
            }
            var _trn = _tg.node_object_id[_ti] == undefined ? undefined : _tg.node_parent[_ti][$ "renderer"];
            _val = { count: _tc, drawn: _trn != undefined && instance_exists(_trn), here_obj: GRID.node_object_id[GRID.node_index_for_cell(_cmd.x, _cmd.y)] != undefined, here: GRID.dyn_index };
            break;
        case "drop":
            // A player's drop: one turnip stack a little to the right.
            // `item`, `dx`: another one, elsewhere.
            drop_item([new LiveItem(_cmd[$ "item"] == undefined ? ItemId.Turnip : string_to_item_id(_cmd.item))], obj_ari.x + (_cmd[$ "dx"] ?? 220), obj_ari.y);
            break;
        case "mine_look":
            // What of this player the mine floor builder reads.
            _val = mt_mines_own_look();
            break;
        case "mines":
            mt_mines_host_set(_cmd.on == true);
            _val = { on: mt_mines_enabled() };
            break;
        case "mine":
            enter_dungeon(_cmd.floor);
            break;
        case "mine_remake":
            // Host: make and send the day's itinerary again (the game picks at
            // most one enemy floor, and not always one); with `enemy`, until
            // it has one. Returns the enemy floor's index or -1.
            var _mrf = -1;
            for (var _mrt = 0; _mrt < 60 && _mrf < 0; _mrt++) {
                ARI.has_seen_arena_level_today = false;
                mt_mines_host_make();
                var _mra = mt_world_state().mine_itin ?? [];
                for (var _mrk = 0; _mrk < array_length(_mra); _mrk++) {
                    if (_mra[_mrk].i == DungeonImpl.Enemy) { _mrf = _mrk; break; }
                }
                if (_cmd[$ "enemy"] != true) { break; }
            }
            _val = { enemy: _mrf };
            break;
        case "mine_side":
            // Enter the mines at `floor` as a player whose Treasure Hunter
            // perk put the treasure room on exactly that floor (the game's
            // own side-room path, DungeonRunner).
            var _sit = create_dungeon_itinerary(undefined);
            var _srun = new DungeonRunner(_sit, _cmd.floor);
            var _slv = try_create_side_room(_cmd[$ "ritual"] == true ? DungeonImpl.Ritual : DungeonImpl.Treasure, _cmd.floor, 0);
            if (_slv == undefined) { throw "no treasure room for floor " + string(_cmd.floor); }
            _srun.mt_shared = mt_world_state().mine_seed;
            _srun.side_levels[_cmd.floor] = _slv;
            var _stx = goto_gm_room(_srun.current_level().gm_room, false);
            _stx.new_dungeon_runner = _srun;
            _val = { room: string(_slv.gm_room) };
            break;
        case "room_here":
            // The GameMaker room and how many grid nodes hold an object.
            var _rn = 0;
            for (var _ri2 = 0; _ri2 < GRID.node_len; _ri2++) { if (GRID.node_object_id[_ri2] != undefined) { _rn += 1; } }
            _val = { room: string(room()), objects: _rn, side: DUNGEON_RUNNER == undefined ? undefined : (DUNGEON_RUNNER.current_level()[$ "is_side_room"] == true) };
            break;
        case "roots_here":
            // The roots of every object in this room.
            _val = { roots: [] };
            for (var _rh = 0; _rh < GRID.node_len; _rh++) {
                if (GRID.node_object_id[_rh] != undefined && GRID.node_parent[_rh].top_left_x == _rh % GRID.dims.x && GRID.node_parent[_rh].top_left_y == _rh div GRID.dims.x) {
                    array_push(_val.roots, [_rh % GRID.dims.x, _rh div GRID.dims.x]);
                }
            }
            break;
        case "root_here":
            // Is an object rooted at x, y in this room?
            _val = { object: mt_sync_find_by_root(GRID, _cmd.x, _cmd.y) != undefined };
            break;
        case "mine_break":
            // Break the first breakable object next to the player on this floor.
            var _mb = 0;
            for (var _mi = 0; _mi < GRID.node_len && _mb == 0; _mi++) {
                if (GRID.node_object_id[_mi] != undefined && GRID.node_parent[_mi].top_left_x == _mi % GRID.dims.x && GRID.node_parent[_mi].top_left_y == _mi div GRID.dims.x
                    && object_id_to_object_category(GRID.node_object_id[_mi]) == ObjectCategory.Breakable) {
                    erase_object_node(GRID, _mi);
                    _val = { x: _mi % GRID.dims.x, y: _mi div GRID.dims.x };
                    _mb = 1;
                }
            }
            break;
        case "look":
            // The farmhand's look (skin tone of the selected preset); `set` changes it.
            var _lp = ARI.presets.get(ARI.preset_index_selected);
            if (_cmd[$ "set"] != undefined) { _lp.skin_tone = _cmd.set; }
            var _lk = mt_players_look();
            _val = { tone: _lp.skin_tone, parts: is_struct(_lk) && is_array(_lk[$ "assets"]) ? array_length(_lk.assets) : -1 };
            break;
        case "ui_show":
            // Put one of the mod's screens up, for looking at it.
            switch (_cmd.kind) {
                case "status": mt_menu_open(); break;
                case "options": mt_panel_open(); break;
                case "bed": mt_night_state().bed = true; mt_night_show_popup(); break;
                case "morning": mt_night_wait_morning(); break;
                case "notice": mt_menu_notice("Multiplayer", "A sample notice that is long enough to wrap onto a second line."); break;
                case "toast": mt_ui_toast("Mia joined"); break;
            }
            break;
        case "title_button":
            // The Multiplayer button on the title screen: its state, and (tap) a click on it.
            var _tb = __mt_rt().title_button;
            if (_tb == undefined) { _val = { exists: false }; break; }
            if (_cmd[$ "tap"] == true) { ANCHOR.tap_node(_tb); }
            _val = {
                exists: true, unlocked: _tb.is_unlocked(), alpha: _tb.get_alpha(),
                x: _tb.get_x(), y: _tb.get_y(), ready: mt_title_ready(), w: _tb.width, h: _tb.height,
                popup: ANCHOR.get_menu(Menu.Popup) != undefined, screen_h: ANCHOR.screen_canvas.height,
                hovers: _tb.listens_for_hovers, taps: _tb.listens_for_taps, enabled: _tb.safe_enabled,
                run_logic: _tb.run_logic, bbox: [_tb.cache_bbox_left, _tb.cache_bbox_top, _tb.cache_bbox_right, _tb.cache_bbox_bottom],
                rows: [],
            };
            var _tmenu = ANCHOR.get_menu(Menu.Title);
            if (_tmenu != undefined) {
                for (var _ri = 0; _ri < array_length(_tmenu.pilot.map); _ri++) {
                    var _rr = _tmenu.pilot.map[_ri];
                    for (var _rc = 0; _rc < array_length(_rr); _rc++) {
                        var _n = _rr[_rc];
                        if (_n == undefined) { continue; }
                        array_push(_val.rows, { row: _ri, y: _n.get_y(), h: _n.height, hovers: _n.listens_for_hovers, taps: _n.listens_for_taps, unlocked: _n.safe_unlocked, bbox: [_n.cache_bbox_left, _n.cache_bbox_top, _n.cache_bbox_right, _n.cache_bbox_bottom] });
                    }
                }
            }
            break;
        case "customization_state":
            _val = { open: ANCHOR.get_menu(Menu.Customization) != undefined };
            break;
        case "customization_close":
            var _cm = ANCHOR.get_menu(Menu.Customization);
            if (_cm != undefined) {
                _cm.close();
                try { ANCHOR.free_node(_cm.continue_button); } catch (_ce) {}
            }
            break;
        case "selftest":
            // Pure-logic checks, run inside the real game (see tools/gametest scenario unit_pure_logic).
            _val = { results: [] };
            var _r = _val.results;
            array_push(_r, { name: "all_ready_yes", ok: mt_night_all_ready([1, 2, 3], [3, 1, 2]) });
            array_push(_r, { name: "all_ready_missing", ok: !mt_night_all_ready([1, 2, 3], [1, 2]) });
            array_push(_r, { name: "all_ready_empty", ok: !mt_night_all_ready([], [1]) });
            array_push(_r, { name: "most_ready_two_of_two", ok: !mt_night_most_ready(2, 1) && mt_night_most_ready(3, 2) && !mt_night_most_ready(4, 2) });
            array_push(_r, { name: "all_ready_extra_ids_ignored", ok: mt_night_all_ready([1, 2], [1, 2, 9]) });
            var _sp = mt_money_split(201, [1, 2], 1);
            array_push(_r, { name: "split_odd_to_host", ok: _sp[$ "1"] == 101 && _sp[$ "2"] == 100 });
            var _sp3 = mt_money_split(10, [1, 2, 3], 2);
            array_push(_r, { name: "split_three_total", ok: _sp3[$ "1"] + _sp3[$ "2"] + _sp3[$ "3"] == 10 && _sp3[$ "2"] == 4 });
            // Two put turnips in, one takes some of its own out again, then the other all it finds.
            var _bs1 = { now: {}, own: {} };
            var _bw = [["host", 5], ["a", 8], ["host", 6], ["a", 2]];
            for (var _bi = 0; _bi < array_length(_bw); _bi++) {
                var _bnow = { t: { n: _bw[_bi][1], v: 10 } };
                mt_money_bin_note(_bs1, _bnow, _bw[_bi][0]);
                _bs1.now = _bnow;
                if (_bi == 1) { var _bo = mt_money_bin_owners(_bs1); array_push(_r, { name: "bin_two", ok: _bo.host == 50 && _bo.a == 30 }); }
                if (_bi == 2) { var _bo2 = mt_money_bin_owners(_bs1); array_push(_r, { name: "bin_own_first", ok: _bo2.host == 30 && _bo2.a == 30 }); }
            }
            var _bo3 = mt_money_bin_owners(_bs1);
            array_push(_r, { name: "bin_rest", ok: _bo3.host == 20 && (_bo3[$ "a"] ?? 0) == 0 });
            array_push(_r, { name: "split_none", ok: array_length(struct_get_names(mt_money_split(5, [], 1))) == 0 });
            array_push(_r, { name: "advice_port", ok: string_pos("port", mt_host_error_advice("cannot host: cannot listen on 0.0.0.0:7777")) > 0 });
            array_push(_r, { name: "advice_password", ok: string_pos("password", mt_host_error_advice("wrong password: this relay has a password of its own")) > 0 });
            array_push(_r, { name: "advice_retry", ok: string_pos("keeps trying", mt_host_error_advice("cannot reach 203.0.113.1:7777 - retrying")) > 0 });
            array_push(_r, { name: "advice_other", ok: string_pos("port", mt_host_error_advice("version mismatch")) == 0 });
            var _fc = mt_config();
            var _friends_were = _fc.friends;
            var _pw_were = _fc.join_passwords;
            _fc.friends = [{ name: "A", address: "a.invalid" }, { name: "B", address: "b.invalid" }, { name: "B2", address: "b.invalid" }];
            _fc.join_passwords = { };
            _fc.join_passwords[$ "a.invalid"] = "pa";
            _fc.join_passwords[$ "b.invalid"] = "pb";
            mt_mp_forget_friend(1);
            array_push(_r, { name: "forget_shared_address_keeps_password", ok: mt_join_password("b.invalid") == "pb" });
            mt_mp_forget_friend(0);
            array_push(_r, { name: "forget_friend_forgets_password", ok: mt_join_password("a.invalid") == "" && array_length(_fc.friends) == 1 });
            _fc.friends = _friends_were;
            _fc.join_passwords = _pw_were;
            mt_menu_save_config();
            break;
        case "store_stock":
            // Today's stock of a few stores, as this player's game builds it.
            var _stores = [["general", Store.General], ["blacksmith", Store.Blacksmith], ["carpenter", Store.Carpenter],
                ["hayden", Store.Hayden], ["balor", Store.Balor], ["clinic", Store.ValensClinic]];
            _val = {};
            for (var _sti = 0; _sti < array_length(_stores); _sti++) {
                var _cats = create_store_stock(_stores[_sti][1]);
                var _names = [];
                for (var _ci = 0; _ci < _cats.count(); _ci++) {
                    var _its = _cats.get(_ci).items;
                    for (var _ii = 0; _ii < _its.count(); _ii++) { array_push(_names, _its.get(_ii).pretty_print()); }
                }
                _val[$ _stores[_sti][0]] = _names;
            }
            break;
        case "josephine":
            // Talk to Josephine (`do: "talk"`) or choose "turn in" (`do:
            // "turn_in"`), as the game's own story test does (StoryExecutor
            // talk_to, turn_in_quest, interact_with). Only when the game
            // offers it (its can_interact check); the textbox or popup that
            // follows is driven with textbox_next and popup_close.
            var _tis = "find";
            try {
                // `met`: met long ago, as weeks of play leave it (her first
                // talk is otherwise the introduction).
                if (_cmd[$ "met"] == true) { T2R.write("josephine_has_met", true); }
                var _tio = instance_nearest(obj_ari.x, obj_ari.y, npc_id_to_gm_obj_id(NpcId.Josephine));
                _val = { here: _tio != undefined && instance_exists(_tio), done: false, offers: [] };
                _tis = "facts";
                _val.explained = T2R.read("jo_explained_animal_festival");
                _val.arrived = T2R.schedule_current_action_has_arrived(NpcId.Josephine);
                if (_val.here) {
                    _val.x = _tio.x;
                    _val.y = _tio.y;
                    for (var _tij = 0; _tij < _tio.interactions.count(); _tij++) {
                        var _tix = _tio.interactions.get(_tij);
                        array_push(_val.offers, _tix.local_key + "=" + string(_tix.can_interact_callback()));
                    }
                    _tis = "interactions";
                    var _tik = _cmd[$ "do"] == "talk" ? "misc_local/talk" : (_cmd[$ "do"] == "turn_in" ? "misc_local/turn_in_quest_input" : "");
                    var _til = _tio.interactions;
                    var _tia = undefined;
                    for (var _tii = 0; _tii < _til.count(); _tii++) {
                        if (_til.get(_tii).local_key == _tik) { _tia = _til.get(_tii); }
                    }
                    _tis = "check";
                    if (_tia != undefined && _tia.can_interact_callback()) {
                        _tis = "callback";
                        _tia.callback();
                        _val.done = true;
                    }
                }
            } catch (_tie) { throw "josephine, " + _tis + ": " + string(_tie); }
            break;
        case "monsters":
            // The numbered monsters of this floor: where they stand and whose they are.
            // `hit` + `d`: this player's blow takes d health; `near`: stand beside that one;
            // `state` + `n`: put it in that state; `use`: open that mimic.
            var _mol = mt_mines_state().mons;
            if (is_numeric(_cmd[$ "hit"])) { mt_mines_monster(_cmd.hit).inst.hit_points -= _cmd[$ "d"] ?? 1; }
            if (is_numeric(_cmd[$ "near"])) { obj_ari.x = mt_mines_monster(_cmd.near).inst.x + 20; obj_ari.y = mt_mines_monster(_cmd.near).inst.y; }
            if (is_numeric(_cmd[$ "state"])) { mt_mines_monster(_cmd.state).inst.fsm.change_state(_cmd.n); }
            _val = { me: __mt_rt().self_id, l: [] };
            for (var _moi = 0; _moi < array_length(_mol); _moi++) {
                var _mo = _mol[_moi];
                if (_mo.gone || !instance_exists(_mo.inst)) { continue; }
                array_push(_val.l, { i: _mo.i, mid: _mo.mid, alpha: _mo.inst.image_alpha, spr: _mo.inst.sprite_index == undefined ? "" : asset_to_string(_mo.inst.sprite_index), z: _mo.inst.z, x: _mo.inst.x, y: _mo.inst.y, hp: _mo.inst.hit_points, ow: _mo[$ "ow"] ?? -1, share: _mo[$ "share"] == true, rest: _mo[$ "rest"] == true, state: _mo.inst.fsm.current_state_id(), speed: _mo.inst.image_speed });
            }
            break;
        case "monster_only":
            // The floor with one monster of this kind (or none) and no other, numbered anew.
            with (par_monster) { skip_destroy_logic = true; instance_destroy(); }
            // `ground`: it stands on the floor. The game takes one that does not away after half a second.
            if (_cmd[$ "kind"] != undefined) {
                var _moc = spawn_monster(_cmd.x, _cmd.y, string_to_monster_id(_cmd.kind));
                var _mon = GRID.try_node_index_for_room_position(_moc.x, _moc.y);
                _val = { ground: _mon != undefined && GRID.node_terrain_kind[_mon] == TerrainKind.Ground && !GRID.node_collideable[_mon] };
            }
            mt_mines_tag_monsters();
            mt_mines_state().dead = {};
            mt_mines_state().dead_due = false;
            break;
        case "thrown":
            // What monsters threw: this game's own, and what it draws of the others'.
            _val = { own: array_length(mt_monsters_thrown()), seen: instance_number(obj_mt_thrown) };
            break;
        case "villagers":
            // Everyone's schedule and place. `set`: give villager `npc` that schedule.
            if (_cmd[$ "set"] != undefined) { NPCS[_cmd.npc].swap_schedule_request = { schedule_name: _cmd.set, finish: false }; }
            _val = { sched: mt_story_schedules(), at: {} };
            for (var _vi = 0; _vi < NpcId.LEN; _vi++) { _val.at[$ string(_vi)] = string(location_id_to_string(NPCS[_vi].location_position.location_id)); }
            // What they do there: activity, spot, pose, walking.
            _val.busy = {};
            for (var _vb = 0; _vb < NpcId.LEN; _vb++) {
                var _vh = NPCS[_vb].activity_handler;
                if (_vh.activity == undefined || _vh.activity.kind != ActivityKind.TrellisPoint) { continue; }
                _val.busy[$ string(_vb)] = [activity_to_string(_vh.activity.id), _vh.target_location == undefined ? -1 : _vh.target_location.pos.x,
                    _vh.target_location == undefined ? -1 : _vh.target_location.pos.y, NPCS[_vb].animation, _vh.state != ActivityState.Active];
            }
            break;
        case "story_state":
            var _sst = mt_story_state();
            _val = { ready: _sst.ready, due: _sst.due, running: _sst.running, enabled: global.__story_enabled, quests: mt_story_quest_map(), board: REQUEST_BOARD.to_array(), seen: mt_story_seen_list() };
            break;
        case "scene_play":
            // Start one of the game's scenes as its trigger would.
            MIST.request_scene(_cmd.id);
            break;
        case "scene_skip":
            // Skip the running scene as the player's skip does (Mist.gml). Never in the
            // moment a place is entered: it would be built twice in one frame, and the
            // game stops (`instance already dead`).
            mt_dev_state().skip = true;
            break;
        case "pick":
            // As a scene's `__pick_node` (Std.gml): pick the node at x, y of
            // this room with the given pickaxe (default the gold one).
            var _pkd = new TangoDoppel();
            pick_node(GRID, _cmd.x, _cmd.y, ITEM_PROTOTYPES[string_to_item_id(_cmd[$ "item"] ?? "pick_axe_gold")], 0, undefined, _pkd);
            _pkd.resolve();
            break;
        case "scene_flag":
            // As a story scene does: the cutscene pause flag.
            __mt_rt().dev_menu = _cmd.on == true ? true : undefined;
            if (_cmd.on == true) { PAUSE_STATUS = PAUSE_STATUS | PauseStatus.CUTSCENE; }
            else { PAUSE_STATUS = remove_flag(PAUSE_STATUS, PauseStatus.CUTSCENE); }
            break;
        case "items_clear":
            // What a scene start does to loose items in the room.
            var _ic = mt_items_all();
            for (var _icx = 0; _icx < array_length(_ic); _icx++) { _ic[_icx].picked_up = true; instance_destroy(_ic[_icx]); }
            break;
        case "items_dbg":
            _val = mt_items_dev_state();
            break;
        case "park_pile":
            // One dropped pile of `count` waiting in a room nobody is in.
            var _ppl = List();
            for (var _ppi = 0; _ppi < _cmd.count; _ppi++) { _ppl.push(new LiveItem(string_to_item_id(_cmd.item))); }
            GRIDS[LocationId.Farm].lost_items.push({ x: _cmd.x, y: _cmd.y, items: _ppl });
            break;
        case "items_near":
            _val = { items: [] };
            var _gids = mt_items_state().by_inst;
            var _alli = mt_items_all();
            for (var _ia = 0; _ia < array_length(_alli); _ia++) {
                var _io = _alli[_ia];
                var _iom = mt_items_state().meta[$ _gids[$ string(_io.id)] ?? ""];
                array_push(_val.items, { gid: _gids[$ string(_io.id)] ?? "", o: _iom == undefined ? 0 : (_iom[$ "o"] ?? 0), x: _io.x, y: _io.y, item: item_id_to_string(_io.item_id), n: _io.items.count() });
            }
            break;
        case "pickup_nearest":
            // As if the player walked into the closest item.
            if (!instance_exists(obj_item)) { _val = { ok: false }; break; }
            var _near = instance_nearest(obj_ari.x, obj_ari.y, obj_item);
            obj_ari.x = _near.x - 4;
            obj_ari.y = _near.y;
            _near.kill_target = obj_ari.id;
            _near.kill_timer = 6;
            _val = { ok: true };
            break;
        case "inv_count":
            var _cnt = 0;
            for (var _is = 0; _is < ARI.inventory.slots.count(); _is++) {
                var _sl = ARI.inventory.slots.get(_is);
                // `item`: a part of the item's name (`egg`); default the turnip.
                if (_sl.item == undefined) { continue; }
                var _want = _cmd[$ "item"];
                if (is_string(_want) ? string_pos(_want, item_id_to_string(_sl.item.item_id)) > 0 : _sl.item.item_id == ItemId.Turnip) { _cnt += _sl.count; }
            }
            _val = { count: _cnt };
            break;
        case "chest_open":
            var _cni = mt_sync_find_by_root(GRID, _cmd.x, _cmd.y);
            if (_cni == undefined) { throw "no object rooted at " + string(_cmd.x) + "," + string(_cmd.y); }
            var _cnode = GRID.node_parent[_cni];
            if (_cmd[$ "on_table"] == true) {
                // The chest that stands on the table at x, y.
                var _ctg = _cnode.child_grid;
                _cnode = undefined;
                for (var _cti = 0; _cti < _ctg.node_len && _cnode == undefined; _cti++) {
                    if (_ctg.node_object_id[_cti] != undefined) { _cnode = _ctg.node_parent[_cti]; }
                }
                if (_cnode == undefined) { throw "nothing on this table"; }
            }
            mt_dev_note("chest node: " + string(struct_get_names(_cnode)));
            mt_items_use(_cnode);
            break;
        case "menu_spawn":
            // Open one of the game's menus the way a shop would.
            var _mid = _cmd.name == "daycare" ? Menu.Daycare : Menu.Adoption;
            ANCHOR.spawn_menu(_mid);
            _val = { open: ANCHOR.get_menu(_mid) != undefined };
            break;
        case "menu_is_open":
            _val = { open: ANCHOR.get_menu(_cmd[$ "name"] == "daycare" ? Menu.Daycare : Menu.Adoption) != undefined };
            break;
        case "chest_take":
            // Out of the chest at x, y into the bag, as with its menu.
            GRID.node_parent[mt_dev_object_cell(_cmd.x, _cmd.y)].inventory.remove(string_to_item_id(_cmd.item), _cmd.count);
            ARI.give_item(string_to_item_id(_cmd.item), _cmd.count, false, false, false);
            break;
        case "chest_close":
            var _sm = ANCHOR.get_menu(Menu.Storage);
            if (_sm != undefined) { _sm.close(); }
            break;
        case "chest_ask":
            // Ask the host for the chest as an interaction does, but hold its
            // answer until chest_answer.
            var _ai = mt_items_state();
            var _an = GRID.node_parent[mt_sync_find_by_root(GRID, _cmd.x, _cmd.y)];
            mt_items_on_interact(_an);
            __mt_rt().dev_chest_wait = { k: _ai.lock_wait, node: _ai.lock_node };
            _ai.lock_wait = "";     // the real answer is ignored
            break;
        case "chest_answer":
            var _held_ask = __mt_rt().dev_chest_wait;
            var _bi2 = mt_items_state();
            _bi2.lock_wait = _held_ask.k;
            _bi2.lock_node = _held_ask.node;
            mt_items_on_lock_answer(true, -1);
            break;
        case "chest_in_room":
            // Is the chest this player holds open the one that is in the room?
            var _chn = mt_items_state().held_node;
            _val = { held: _chn != undefined, live: _chn != undefined && mt_sync_node_live(_chn) && (_chn.parent_grid == GRID || _chn.parent_grid.node_parent[_chn.parent_grid.node_index_for_cell(_chn.top_left_x, _chn.top_left_y)] == _chn) };
            break;
        case "chest_state":
            _val = mt_items_dev_state();
            break;
        case "wm_enable":
            mt_progress_fulfill_mod(_cmd.i);
            _val = { on: world_mod_enabled(_cmd.i) };
            break;
        case "wm_state":
            _val = { on: world_mod_enabled(_cmd.i), count: array_length(mt_progress_unlocked_list()) };
            break;
        case "scene_mark":
            MIST.mark_scene_has_played(_cmd.id);
            break;
        case "speed":
            // The frame rate the game reaches (the rig may start it faster).
            _val = { avg: fps_average() };
            break;
        case "renown":
            // This player's town rank. `level` sets renown to that level's cost.
            if (is_numeric(_cmd[$ "level"])) { ARI.renown = renown_level_total_cost(_cmd.level); }
            // `museum`: a donation's renown for tonight, as donating gives.
            if (_cmd[$ "museum"] == true) { ARI.pending_renown_entries.push(RenownEntry.MuseumDonation(string_to_item_id("really_round_rock"))); }
            // `lose`: the next report to the host is lost with the connection.
            if (_cmd[$ "lose"] == true) { __mt_rt().dev_lose_rank = true; }
            _val = { owed: __mt_rt()[$ "rank_owed"] != undefined, renown: ARI.renown, level: renown_to_level(ARI.renown), effective: mt_progress_rank_effective(),
                     raised: mt_progress_state()[$ "rank_raised"] ?? 0, separate: mt_farm_state()[$ "rank_separate"] == true };
            break;
        case "mount":
            // This player's mount. `give` sets the default one, as loading an
            // old save does (LoadGame.gml); press Ride with the `key` command.
            if (_cmd[$ "give"] == true && ARI.mount == undefined) { ARI.mount = create_default_mount("mistmare"); }
            // `dress`: another colour, and the first thing it can wear.
            if (_cmd[$ "dress"] == true) {
                var _mdv = ARI.mount.prototype.variants.keys();
                ARI.mount.variant = _mdv[array_length(_mdv) - 1];
                ARI.mount.cosmetic = ARI.mount.prototype.cosmetics.keys()[0];
            }
            _val = {
                has: ARI.mount != undefined,
                can: instance_exists(obj_ari) && obj_ari.can_mount(),
                mounted: instance_exists(obj_ari) && obj_ari.is_mounted(),
                anim: instance_exists(obj_ari) ? obj_ari.par.base_animation() : -1,
                ride_anim: AnimationName.Ride,
            };
            break;
        case "table_chest":
            // The chest on the table at x, y: `put` turnips into it, count them.
            var _tcg = GRID.node_parent[mt_sync_find_by_root(GRID, _cmd.x, _cmd.y)].child_grid;
            _val = { turnips: -1 };
            for (var _tci = 0; _tci < _tcg.node_len; _tci++) {
                if (_tcg.node_object_id[_tci] == undefined) { continue; }
                var _tcv = _tcg.node_parent[_tci].inventory;
                if (_cmd[$ "put"] != undefined) { _tcv.add(ItemId.Turnip, _cmd.put); }
                _val.turnips = _tcv.item_id_quantity(ItemId.Turnip);
                break;
            }
            break;
        case "animal_air":
            // Whether the first animal had its hearts for being outside today, and its hearts.
            _val = { out: get_all_animals().get(0).has_been_outside == true, hp: get_all_animals().get(0).heart_points };
            break;
        case "animal_carry":
            // Pick up the first animal, carry it out of its coop or back in,
            // and put it down: `step` "up", "out", "in" or "down".
            var _aca = get_all_animals().get(0);
            if (_cmd.step == "up") { ARI.held_animal_id = _aca.idx; }
            if (_cmd.step == "down") { ARI.held_animal_id = undefined; }
            if (_cmd.step == "out") { _aca.location_position = new LocationPosition(LocationId.Farm, Vec2(obj_ari.x, obj_ari.y)); }
            if (_cmd.step == "in") { _aca.send_to_stall_point(); }
            _val = { home: _aca.is_home() };
            break;
        case "monster_kill_pair":
            // Two monsters of one kind in the same frame, as a bomb can.
            var _mpl = mt_mines_state().mons;
            _val = { killed: 0 };
            for (var _mpa = 0; _mpa < array_length(_mpl) && _val.killed == 0; _mpa++) {
                for (var _mpb = _mpa + 1; _mpb < array_length(_mpl); _mpb++) {
                    if (_mpl[_mpa].gone || _mpl[_mpb].gone || _mpl[_mpa].mid != _mpl[_mpb].mid) { continue; }
                    if (!instance_exists(_mpl[_mpa].inst) || !instance_exists(_mpl[_mpb].inst)) { continue; }
                    instance_destroy(_mpl[_mpa].inst);
                    instance_destroy(_mpl[_mpb].inst);
                    _val.killed = 2;
                    break;
                }
            }
            break;
        case "monster_kill":
            // This player kills the first monster of the floor, the way the game
            // does when its health runs out (its destroy event counts the kill).
            var _mkn = instance_number(par_monster);
            var _mkv = undefined;
            var _mknum = false;
            if (_mkn > 0) {
                _mkv = instance_find(par_monster, 0);
                var _mkl = mt_mines_state().mons;
                for (var _mki = 0; _mki < array_length(_mkl); _mki++) { if (_mkl[_mki].inst == _mkv) { _mknum = true; } }
                var _mkid = -1;
                try { _mkid = _mkv.config.monster_id; } catch (_emk) {}
                var _mkc0 = 0;
                try { _mkc0 = ARI.monsters_killed[_mkid]; } catch (_emk2) {}
                instance_destroy(_mkv);
                // The game's destroy handler counts the kill after tearing the monster's
                // state machine down; destroying a monster in the middle of its AI can
                // stop that short for some kinds. Count it as the handler would.
                try { if (ARI.monsters_killed[_mkid] == _mkc0) { ARI.monsters_killed[_mkid] += 1; } } catch (_emk3) {}
            }
            _val = { killed: _mkn > 0, before: _mkn, numbered: _mknum };
            break;
        case "couple":
            // What this game knows of the couples. `press`: the button on the first other player, standing by them.
            _val = { list: mt_couple_list(), line: mt_couple_line(), can: false, found: false, held: ARI.held_item() == undefined ? "" : item_id_to_string(ARI.held_item().item_id) };
            if (_cmd[$ "turn"] == true) { obj_ari.set_cardinal(Cardinal.North); }
            _val.kids = [];
            for (var _cki = 0; _cki < array_length(ARI.children); _cki++) { array_push(_val.kids, { n: ARI.children[_cki].name, w: ARI.children[_cki].location }); }
            // `married`: this player (the host) and the first other one, without a wedding.
            if (_cmd[$ "married"] == true) {
                mt_couple_engage(__mt_rt().peer_ids[0], __mt_rt().self_id);
                mt_couple_wed("host");
            }
            // `engaged`: the same two, engaged.
            if (_cmd[$ "engaged"] == true) { mt_couple_engage(__mt_rt().peer_ids[0], __mt_rt().self_id); }
            // `day`: the wedding (or, once married, the child) is tomorrow. Host only.
            if (_cmd[$ "day"] == true) {
                var _cdl = mt_couple_list()[0];
                if (_cdl.m == 1) { _cdl.due = CALENDAR.time + days(1); } else { _cdl.d = CALENDAR.time + days(1); }
                mt_couple_tell();
            }
            // `name`: the naming popup's Confirm. `where`: hold the child or lay it in the cradle.
            if (_cmd[$ "name"] == true && ANCHOR.get_menu(Menu.Popup) != undefined) { ANCHOR.tap_node(ANCHOR.get_menu(Menu.Popup).buttons.first()); }
            if (_cmd[$ "where"] != undefined) { ARI.children[0].set_location(_cmd.where == "me" ? ChildLocation.WithAri : ChildLocation.InCradle); }
            // `ask`: propose to this player, wherever they are. `carry`: the couple's child is with "a" or "b".
            if (_cmd[$ "ask"] != undefined) { mt_couple_ask(_cmd.ask); }
            if (_cmd[$ "carry"] != undefined) { mt_couple_list()[0].k = mt_kids_read([{ i: 0, n: "Kim", t: 0, b: CALENDAR.time, w: _cmd.carry }]); mt_couple_tell(); }
            _val.calendar = ANCHOR.get_menu(Menu.Calendar) != undefined;
            if (_cmd[$ "close"] == true && _val.calendar) { ANCHOR.get_menu(Menu.Calendar).close(); }
            _val.naming = __mt_rt()[$ "naming"] != undefined;
            _val.backs = [];
            for (var _cbi = 0; _cbi < instance_number(obj_mt_player); _cbi++) { array_push(_val.backs, instance_find(obj_mt_player, _cbi)[$ "mt_baby"] ?? ""); }
            _val.scene = MIST.is_running() && MIST.active_cutscene != undefined ? MIST.active_cutscene.id : "";
            _val.partner = instance_exists(obj_mt_partner);
            if (_cmd[$ "press"] != undefined) {
                var _mtc = instance_find(obj_mt_mate, 0);
                obj_ari.x = _mtc.x + 14;
                obj_ari.y = _mtc.y;
                obj_ari.set_cardinal(Cardinal.West);
                _val.can = _mtc.has_potential_interactions();
                _val.found = find_nearest_interactable(ds_list_create(), obj_ari) == _mtc.id;
                var _mtf = _mtc.attempt_interact(true);
                if (_mtf != undefined) { _mtf(); }
            }
            break;
        case "lying":
            _val = { lying: __mt_rt()[$ "lying"] != undefined, x: obj_ari.x, y: obj_ari.y, open: mt_sync_spot_open(GRID, obj_ari.x, obj_ari.y), anim: obj_ari.par.base_animation(), scene: MIST.is_running(), asleep: obj_ari.par.base_animation() == AnimationName.SleepLoop, others: [] };
            for (var _lyi = 0; _lyi < instance_number(obj_mt_player); _lyi++) {
                var _lyg = instance_find(obj_mt_player, _lyi);
                array_push(_val.others, { x: _lyg.x, y: _lyg.y, asleep: _lyg.mt_anim == AnimationName.SleepLoop, depth: _lyg.depth, own: obj_ari.depth, hidden: mt_peer(_lyg.mt_peer_id) != undefined && mt_peer(_lyg.mt_peer_id).hidden });
            }
            break;
        case "pet_touch":
            // Pet the other player's pet as the button does.
            var _ptc = instance_exists(obj_mt_pet) ? instance_find(obj_mt_pet, 0) : undefined;
            if (_ptc == undefined) { throw "no pet of another player here"; }
            obj_ari.x = _ptc.x + 10;
            obj_ari.y = _ptc.y;
            obj_ari.cardinal = Cardinal.West;
            _val = { can: _ptc.has_potential_interactions(), found: find_nearest_interactable(ds_list_create(), obj_ari) == _ptc.id };
            var _ptf = _ptc.attempt_interact(true);
            if (_ptf != undefined) { _ptf(); }
            break;
        case "pet_monsters":
            // Personal things (MECHANICS.md): this game's pet and monsters.
            // `spawn` = a monster id put next to the player, as the game's
            // own test suite does.
            if (is_numeric(_cmd[$ "spawn"]) && instance_exists(obj_ari)) { spawn_monster(obj_ari.x + 48, obj_ari.y, _cmd.spawn); }
            _val = {
                pet_unlocked: PET != undefined && PET.unlocked(),
                patted: PET != undefined && PET.has_been_pat,
                pets: instance_number(obj_pet),
                monsters: instance_number(par_monster),
                first: instance_number(par_monster) > 0 ? [instance_find(par_monster, 0).x, instance_find(par_monster, 0).y] : [],
            };
            break;
        case "calendar":
            // Set the day (0 = Spring 1, Monday) on this game; without `day`
            // only read it.
            if (_cmd[$ "day"] != undefined) { CALENDAR.time = days(_cmd.day); }
            _val = { cal: CALENDAR.time, day_type: CALENDAR.day_type(), season: CALENDAR.season(), year: CALENDAR.year() };
            break;
        case "unlocks":
            // What this player may do, by the game's own requirement checks
            // (several are the player's own scene history), and the market.
            _val = {
                market_req: requirements_pass(Requirement.SaturdayMarketUnlocked),
                market_active: SATURDAY_MARKET.active,
                essence: requirements_pass(Requirement.CollectEssence),
                statue: requirements_pass(Requirement.SpeakToStatue),
                shrine: requirements_pass(Requirement.UseDragonShrine),
                mines: requirements_pass(Requirement.OpenedMines),
                lost_found: requirements_pass(Requirement.UnlockedLostAndFound),
                summit: requirements_pass(Requirement.UnlockedSummit),
                deep_woods: requirements_pass(Requirement.UnlockedDeepWoods),
                day_type: CALENDAR.day_type(),
                cal: CALENDAR.time,
            };
            var _stalls = 0;
            for (var _si = 0; _si < array_length(SATURDAY_MARKET.stalls); _si++) { if (SATURDAY_MARKET.stalls[_si]) { _stalls += 1; } }
            _val.market_stalls = _stalls;
            break;
        case "fish_trap":
            // Bait the beach fish trap as the game does, or read it.
            // `open`: empty it as collecting the haul does.
            if (_cmd[$ "bait"] == true) { FISH_TRAP_TIMESTAMP = CALENDAR.time; FISH_TRAP_RARITY = "common"; }
            if (_cmd[$ "open"] == true) { FISH_TRAP_TIMESTAMP = undefined; FISH_TRAP_RARITY = undefined; }
            _val = { baited: FISH_TRAP_TIMESTAMP != undefined, at: FISH_TRAP_TIMESTAMP };
            break;
        case "scene_removals":
            // The objects a scene takes away as it ends (the mines door).
            trigger_scene_object_removals(_cmd.id);
            break;
        case "object_in":
            // How many nodes of an object a location holds.
            var _og = GRIDS[string_to_location_id(_cmd.location)];
            var _oid = string_to_object_id(_cmd.object);
            var _on = 0;
            for (var _oi = 0; _oi < _og.node_len; _oi++) { if (_og.node_object_id[_oi] == _oid) { _on += 1; } }
            _val = { count: _on };
            break;
        case "ripen":
            // The crop at x, y of this room, ready to pick.
            var _rpn = GRID.node_parent[GRID.node_index_for_cell(_cmd.x, _cmd.y)];
            _rpn.stage = _rpn.prototype.day_to_stage.last();
            _val = { ripe: can_interact(_rpn), count: _rpn.prototype.count, item: item_id_to_string(_rpn.prototype.harvest) };
            break;
        case "lost_count":
            // `item` in this player's Lost and Found, on this farm's ground and in the room.
            _val = { box: LOST_AND_FOUND.item_id_quantity(string_to_item_id(_cmd.item)), ground: 0 };
            for (var _lci = 0; _lci < GRIDS[LocationId.Farm].lost_items.count(); _lci++) {
                var _lce = GRIDS[LocationId.Farm].lost_items.get(_lci).items;
                if (_lce.first().item_id == string_to_item_id(_cmd.item)) { _val.ground += _lce.count(); }
            }
            break;
        case "yearly_ban":
            // An item that a shop sells once a year (`set`: bought).
            if (_cmd[$ "set"] == true) { ARI.annual_item_purchase_bans[string_to_item_id(_cmd.item)] = true; }
            _val = { banned: ARI.annual_item_purchase_bans[string_to_item_id(_cmd.item)] };
            break;
        case "festival_partner":
            // Who this player goes to today's festival with (`set`: Juniper).
            if (_cmd[$ "set"] == true) { ARI.festival_date_partner = NpcId.Juniper; }
            _val = { partner: ARI.festival_date_partner != undefined };
            break;
        case "animal_ribbon":
            // The first animal's ribbon of the Animal Festival (`tier`: it won one here).
            var _arb = get_all_animals().get(0);
            if (_cmd[$ "tier"] != undefined) { _arb.festival_tier = _cmd.tier; }
            _val = { tier: _arb.festival_tier ?? -1 };
            break;
        case "scene_seen":
            if (_cmd[$ "set"] == true) { MIST.scene_history.insert(_cmd.id); }
            _val = { seen: MIST.scene_history.contains(_cmd.id), mods: array_length(mt_progress_unlocked_list()) };
            break;
        case "wm_probe":
            // What do the world mods' requirements look like? (spike)
            _val = { mods: [] };
            for (var _wi = 0; _wi < WorldMod.LEN; _wi++) {
                var _req = WORLD_MODS[_wi].requirements;
                var _entry = { i: _wi, name: string(_wi), on: world_mod_enabled(_wi), req: [] };
                if (is_array(_req)) {
                    for (var _ri = 0; _ri < array_length(_req); _ri++) {
                        if (_req[_ri] != undefined && !(is_array(_req[_ri]) && array_length(_req[_ri]) == 0)) {
                            array_push(_entry.req, [_ri, string(_req[_ri])]);
                        }
                    }
                } else { _entry.req = string(_req); }
                array_push(_val.mods, _entry);
            }
            break;
        case "wallet":
            if (_cmd[$ "now"] == true) { mt_money_apply_mode(_cmd.mode); } else { mt_money_request_mode(_cmd.mode); }
            _val = { mode: mt_money_state().mode, pending: mt_money_state().pending };
            break;
        case "spend":
            // A purchase: change gold the way the game does.
            ARI.modify_gold(-_cmd.amount);
            break;
        case "bin_put":
            mt_dev_bin().inventory.add(ItemId.Turnip, _cmd[$ "count"] ?? 1);
            break;
        case "bin_info":
            var _bn = mt_dev_bin();
            var _bx = _bn.top_left_x;
            var _by = _bn.top_left_y;
            var _in_grid = _bx >= 0 && _by >= 0 && _bx < GRID.dims.x && _by < GRID.dims.y && GRID.node_parent[GRID.node_index_for_cell(_bx, _by)] == _bn;
            var _bs = mt_sync_state();
            _val = {
                x: _bx, y: _by, in_grid: _in_grid, bins: shipping_bins().count(), storage: STORAGE_NODES.count(),
                cat: string(object_id_to_object_category(_bn.object_id)), synced: mt_sync_object_synced(_bn.object_id),
                known: _bs.sigs[$ (string(_bx) + ":" + string(_by))] != undefined, grid_shared: mt_sync_grid_shared(GRID),
                tracking: _bs.grid == GRID, player: [floor(obj_ari.x / MT_CELL), floor(obj_ari.y / MT_CELL)],
                adopted: _bs.adopted, sent: _bs.sent, received: _bs.received,
            };
            break;
        case "storage_stale":
            // Entries of STORAGE_NODES that stand in no grid of the world.
            var _stale = 0;
            var _live = 0;
            for (var _si = 0; _si < STORAGE_NODES.count(); _si++) {
                if (mt_sync_node_live(STORAGE_NODES.get(_si))) { _live += 1; } else { _stale += 1; }
            }
            _val = { stale: _stale, live: _live };
            break;
        case "forage_lists":
            // How many positions the game keeps for forage and dig sites (X58).
            var _fc = 0;
            var _dc2 = 0;
            for (var _fi = 0; _fi < LocationId.LEN; _fi++) {
                var _fl = FORAGEABLES.candidate_positions[_fi];
                if (_fl != undefined) { _fc += _fl.count(); }
                var _dl = ARCHAEOLOGY.dig_sites_per_room[_fi];
                if (_dl != undefined) { _dc2 += _dl.generic.count() + _dl.special.count(); }
            }
            _val = { forage: _fc, dig: _dc2 };
            break;
        case "bin_value":
            _val = { value: mt_money_bin_total() };
            break;
        case "gold":
            if (_cmd[$ "set"] != undefined) { ARI.set_gold(_cmd.set); }
            if (_cmd[$ "add"] != undefined) { ARI.modify_gold(_cmd.add); }
            _val = { gold: ARI.gold };
            break;
        case "menu_open":
            // Freeze only this game, as an open menu does.
            // `stuck`: as one that failed while it opened leaves it.
            __mt_rt().dev_menu = _cmd[$ "stuck"] != true;
            PAUSE_STATUS = PAUSE_STATUS | PauseStatus.MENU;
            break;
        case "menu_close":
            __mt_rt().dev_menu = undefined;
            PAUSE_STATUS = remove_flag(PAUSE_STATUS, PauseStatus.MENU);
            break;
        case "setmpd":
            MINUTES_PER_DAY = _cmd.value;
            break;
        case "gold_get":
            _val = { gold: ARI.gold };
            break;
        case "mine_info":
            // The day's dungeon rooms as this game knows them.
            var _mw = mt_world_state();
            var _dm = mt_mines_state();
            var _dg = [];
            var _da = [];
            for (var _dk = 0; _dk < array_length(_dm.mons); _dk++) { array_push(_dg, _dm.mons[_dk].gone ? 1 : 0); array_push(_da, instance_exists(_dm.mons[_dk].inst) ? 1 : 0); }
            var _dkr = [];
            try { for (var _dki = 0; _dki < array_length(ARI.monsters_killed); _dki++) { if (ARI.monsters_killed[_dki] != 0 || (_dm.killed_seen[$ string(_dki)] ?? 0) != 0) { array_push(_dkr, [_dki, ARI.monsters_killed[_dki], _dm.killed_seen[$ string(_dki)] ?? 0]); } } } catch (_dke) {}
            _val = { shared: mt_mines_here(), need: DUNGEON_RUNNER == undefined ? -1 : DUNGEON_RUNNER.ladder_score_needed, score: DUNGEON_RUNNER == undefined ? -1 : DUNGEON_RUNNER.ladder_score, ladders: instance_number(obj_dungeon_ladder_down), mons_floor: _dm.mons_floor, room: mt_mines_room(), gone: _dg, alive: _da, mids: array_map(_dm.mons, function(_e) { return _e.mid; }), kills: _dkr, mk_sent: mt_mines_state()[$ "mk_sent"] ?? 0, mk_recv: mt_mines_state()[$ "mk_recv"] ?? 0, known: _mw.mine_itin != undefined, rooms: _mw.mine_itin ?? [], enabled: mt_mines_enabled(), setting: _mw.mines, kinds: [] };
            // Each floor's kind by name (`enemy`, `treasure`, ...).
            for (var _mk = 0; _mk < array_length(_val.rooms); _mk++) { array_push(_val.kinds, dungeon_impl_to_string(_val.rooms[_mk].i)); }
            break;
        case "arena":
            // This game's enemy floor: its kind, its fight (`none`, `fighting`,
            // `finished`), the monsters
            // left. `clear`: remove this game's monsters, as beating them does
            // for the floor's check (Game.gml: none left ends the fight).
            // Take the monsters out of play: deactivated instances are not
            // counted by instance_number (the fight's end check) and run no
            // code. Destroying them breaks paired monsters
            // (obj_monster_rock_stack), and at 0 hit points some still hit.
            if (_cmd[$ "clear"] == true) { instance_deactivate_object(par_monster); }
            // `heal`: full health, so a player standing still in the fight
            // is not beaten while the test waits.
            // `god_mode` is the game's own debug flag: nothing hurts the player.
            if (_cmd[$ "heal"] == true) { ARI.set_health(ARI.get_max_health()); if (instance_exists(obj_ari)) { obj_ari.god_mode = true; } }
            var _dr = DUNGEON_RUNNER;
            // `hit_chest`: a sword catches the locked reward chest.
            if (_cmd[$ "hit_chest"] == true) {
                // Beside it, as whoever swings is.
                var _ahc = obj_dungeon_ladder_down.linked_chest;
                obj_ari.x = _ahc.renderer.x;
                obj_ari.y = _ahc.renderer.y + 24;
                _ahc.hitpoints -= 1;
            }
            // Whether the chest the closing scene will open is really in the room.
            // (Reading it throws on a floor without a fight.)
            var _alc = undefined;
            try { _alc = obj_dungeon_ladder_down.linked_chest; } catch (_eal) {}
            _val = {
                chest_hp: _alc == undefined ? -1 : _alc.hitpoints,
                chest_live: _alc != undefined && instance_exists(_alc.renderer),
                kind: (_dr == undefined || !is_dungeon_room(room())) ? "" : dungeon_impl_to_string(_dr.current_level().impl),
                state: _dr == undefined ? "" : (_dr.finished_enemy_floor == EnemyFloorState.Finished ? "finished" : (_dr.finished_enemy_floor == EnemyFloorState.OnGoing ? "fighting" : "none")),
                monsters: instance_number(par_monster),
                scene: MIST.is_running(),
                // Why the fight might not end: the game's pause flags
                // (Pause.gml) and the player's state (Game.gml checks both).
                pause: PAUSE_STATUS,
                normal: instance_exists(obj_ari) ? obj_ari.is_in_normal_state() : false,
                menus: [],
            };
            for (var _amo = 0; _amo < ANCHOR.open_menus.count(); _amo++) { array_push(_val.menus, menu_to_string(ANCHOR.open_menus.get(_amo).type)); }
            var _apo = ANCHOR.get_menu(Menu.Popup);
            if (_apo != undefined) {
                _val.popup = string(_apo[$ "title"] == undefined ? "" : _apo.title[$ "text"]) + " | " + string(_apo[$ "body_text"] == undefined ? "" : _apo.body_text[$ "text"]);
            }
            break;
        case "corrupt_batch":
            __mt_rt().dev_corrupt_batch = true;
            break;
        case "ghost_draw_fail":
            __mt_rt().dev_ghost_draw_fails = _cmd.on == true;
            break;
        case "farm_cell":
            // The farm's soil at (x, y), also while no room is loaded.
            var _fg = GRIDS[LocationId.Farm];
            var _fni = _fg.node_index_for_cell(_cmd.x, _cmd.y);
            _val = { gk: _fg.node_terrain_ground_kind[_fni], wet: _fg.node_terrain_is_watered[_fni] == true };
            break;
        case "send_soil":
            // A farm soil change sent to the host as it stands, bypassing the
            // scan: "tilled and wet", and claiming to have seen everything.
            mt_send(MT_TO_HOST, { t: "wt", g: mt_sync_grid_ref(GRIDS[LocationId.Farm]), c: [[_cmd.x, _cmd.y, GroundKind.Soil, 1]], b: 1000000000 });
            break;
        case "popup_close":
            var _pc = ANCHOR.get_menu(Menu.Popup);
            _val = { closed: _pc != undefined };
            if (_pc != undefined) { _pc.close(); }
            break;
        case "send_raw":
            // Send any game message, as a modified or buggy game could (R6).
            mt_send(_cmd[$ "to"] ?? MT_TO_ALL, _cmd.d);
            break;
        case "hello_as":
            // Host: a farmhand's hello arriving under player number `id`, as
            // when it reconnects before its old connection is known to be gone.
            mt_money_on_hello({ id: _cmd.id, name: "Again" }, { fh: _cmd.fh, run: _cmd[$ "run"] ?? "" });
            _val = { peers: mt_money_state().peer_fhid };
            break;
        case "set_fhid":
            // As a farmhand save copied to a second computer would have (R7).
            var _ft = mt_farm_state();
            (is_struct(_ft.tag) ? _ft.tag : _ft.pending).fhid = string(_cmd.fhid);
            break;
        case "hold_apply":
            __mt_rt().dev_hold_apply = _cmd.on == true;
            break;
        case "upper_floor":
            if (_cmd[$ "set"] != undefined) { DECOR.upper_floor = _cmd.set == true; }
            _val = { upper_floor: DECOR.upper_floor == true };
            break;
        case "resync":
            // Guest: ask the host for a snapshot again, as the next morning does.
            var _rs = mt_sync_state();
            _rs.want_snapshot = true;
            _rs.requested_frame = -100000;
            break;
        case "apply_throws":
            __mt_rt().dev_apply_throws = _cmd.on == true;
            break;
        case "tick_throws":
            __mt_rt().dev_tick_throws = string(_cmd[$ "part"] ?? "");
            break;
        case "corrupt_snapshot":
            // Host: every outgoing snapshot carries one location no guest can load (N7).
            mt_sync_state().dev_corrupt = (_cmd[$ "on"] == false) ? undefined : string_to_location_id(_cmd[$ "room"] ?? "farm");
            break;
        case "map":
            // The open map: its page, and the other players on it. `page` turns to another.
            var _mpm = ANCHOR.get_menu(Menu.Map);
            if (_mpm != undefined && is_string(_cmd[$ "page"])) { _mpm.select_location(string_to_location_id(_cmd.page)); }
            _val = { open: _mpm != undefined, page: _mpm == undefined ? "" : location_id_to_string(_mpm.selected_location_id),
                here: _mpm == undefined ? [] : (_mpm[$ "mt_here"] ?? []) };
            break;
        case "offline_notice":
            var _of = mt_farm_state();
            _val = { shown: _of.gone_shown, popup: ANCHOR.get_menu(Menu.Popup) != undefined, load_failed: _of.load_failed, host_left: _of.host_left, was_joined: _of.was_joined };
            break;
        case "ipc_fail":
            // The next N message-batch writes fail (N6).
            __mt_rt().dev_fail_writes = _cmd[$ "count"] ?? 90;
            __mt_rt().dev_fail_control = _cmd[$ "control"] == true;
            break;
        case "ledger":
            // The wallet ledger as this game sees it (the host's is the record).
            _val = mt_money_ledger_dev();
            break;
        case "time":
            CLOCK.jump(_cmd.clk);
            break;
        case "pause":
            __mt_rt().dev_menu = _cmd.on ? true : undefined;
            PAUSE_STATUS = _cmd.on ? set_flag(PAUSE_STATUS, PauseStatus.MENU) : remove_flag(PAUSE_STATUS, PauseStatus.MENU);
            break;
        case "weather":
            WEATHER.set_weather(_cmd.w);
            break;
        // --- shortcuts: set the session up directly, through the same
        // functions the screens use (the 60+ scenarios not about menus) ---
        case "session_host":
            // In a loaded farm, with its current settings (or the ones given).
            var _hs = mt_host_setup_current();
            if (_cmd[$ "password"] != undefined) { _hs.password = string(_cmd.password); }
            if (_cmd[$ "wallet"] != undefined) { _hs.wallet = string(_cmd.wallet); }
            if (_cmd[$ "mines"] != undefined) { _hs.mines = _cmd.mines == true; }
            if (_cmd[$ "bedtime"] != undefined) { _hs.bedtime = string(_cmd.bedtime); }
            if (_cmd[$ "rank"] != undefined) { _hs.rank = string(_cmd.rank); }
            mt_host_begin(_hs);
            break;
        case "session_join":
            // A farmhand in the world (re)joins its host.
            mt_menu_set("join", string(_cmd.addr));
            break;
        case "host_key":
            // X44: read the key, or change it (a stranger hosting the farm id).
            var _hkf = mt_farm_state();
            var _hkt = is_struct(_hkf.tag) ? _hkf.tag : _hkf.pending;
            if (_cmd[$ "set"] != undefined && is_struct(_hkt)) { _hkt.hk = _cmd.set; }
            _val = { key: is_struct(_hkt) ? string(_hkt[$ "hk"] ?? "") : "" };
            break;
        case "opening_skip":
            // Skips the running scene, or closes what waits for the player (the opening).
            _val = { scene: false, location: "", creation: false };
            // Between the title and the world half of this does not exist yet.
            try {
                _val.creation = ANCHOR.get_menu(Menu.Customization) != undefined;
                _val.scene = MIST.is_running();
                if (_val.scene && !MIST.skip_in_progress) { skip_current_cutscene(); }
                if (_val.creation && _cmd[$ "start"] == true) { ANCHOR.tap_node(ANCHOR.get_menu(Menu.Customization).continue_button); }
                _val.location = string(location_id_to_string(GRID.location_id));
            } catch (_es) { _val.error = string(_es); }
            break;
        case "session_off":
            mt_menu_set("off");
            break;
        case "friend_add":
            array_push(mt_config().friends, { name: string(_cmd.name), address: string(_cmd.addr) });
            mt_menu_save_config();
            break;
        // --- driving the real screens like a player ---
        case "ui_open":
            switch (_cmd.page) {
                case "join": mt_mp_open("join"); break;
                case "host": mt_mp_open("host"); break;
                case "panel": mt_menu_open(); break;
                case "journal": mt_dev_open_journal(); break;
                case "notice": mt_menu_notice("Multiplayer", "A sample notice."); break;
            }
            break;
        case "fake_lan":
            // The nearby list the Join tab shows ("games" omitted: the real one).
            __mt_rt().dev_lan = _cmd[$ "games"];
            break;
        case "fake_steam":
            // What the helper program would report ("steam" omitted: the real one).
            __mt_rt().dev_steam = _cmd[$ "steam"];
            if (_cmd[$ "update"] != undefined) { __mt_rt().dev_update = _cmd.update; }
            if (_cmd[$ "update_by_hand"] != undefined) { __mt_rt().dev_update_by_hand = _cmd.update_by_hand; }
            break;
        case "fake_people":
            // More players in the panel (names), and things they said.
            __mt_rt().dev_people = _cmd[$ "names"];
            for (var _fp = 0; _fp < array_length(_cmd[$ "said"] ?? []); _fp++) { mt_chat_add(_cmd.said[_fp][0], _cmd.said[_fp][1]); }
            break;
        case "join_probe":
            // Join an address; with `again`, cancel at once and join once more.
            mt_farm_begin_join("203.0.113.1", "", true, false);
            if (_cmd.again == true) {
                mt_farm_cancel_join();
                mt_farm_begin_join("203.0.113.1", "", true, false);
            }
            break;
        case "join_probe_end":
            var _pj = mt_farm_state().join;
            _val = { polls: _pj == undefined ? 0 : _pj.polls };
            mt_farm_cancel_join();
            break;
        case "ui_page":
            var _pg = __mt_rt()[$ "ui_page"];
            var _labels = [];
            if (_pg != undefined) { for (var _li = 0; _li < array_length(_pg.items); _li++) { array_push(_labels, _pg.items[_li].label); } }
            if (_cmd[$ "boxes"] == true) { _val = mt_dev_page_boxes(_pg); break; }
            _val = { id: _pg == undefined ? "" : _pg.id, seq: __mt_rt()[$ "ui_page_seq"] ?? 0, labels: _labels, popup: ANCHOR.get_menu(Menu.Popup) != undefined, open: ANCHOR.get_menu(Menu.Popup) != undefined && ANCHOR.get_menu(Menu.Popup).canvas.is_unlocked(), settings: ANCHOR.get_menu(Menu.Settings) != undefined };
            break;
        case "ui_tap":
            // Tap the button with this label (exact, else the first that starts with it).
            var _tp = __mt_rt()[$ "ui_page"];
            var _hit = undefined;
            if (_tp != undefined) {
                for (var _ti = 0; _ti < array_length(_tp.items) && _hit == undefined; _ti++) { if (_tp.items[_ti].label == _cmd.label && _tp.items[_ti].node != undefined) { _hit = _tp.items[_ti].node; } }
                for (var _tj = 0; _tj < array_length(_tp.items) && _hit == undefined; _tj++) { if (string_pos(_cmd.label, _tp.items[_tj].label) == 1 && _tp.items[_tj].node != undefined) { _hit = _tp.items[_tj].node; } }
            }
            if (_hit == undefined) { throw "no button " + string(_cmd.label) + " on page " + (_tp == undefined ? "none" : _tp.id); }
            ANCHOR.tap_node(_hit);
            if (_cmd[$ "watch"] == true) { __mt_rt().dev_fade = []; new_chain().append(LinkId.Await, mt_dev_fade_step); }
            break;
        case "ui_frames":
            // What was on screen in each frame since a watched tap: all windows together,
            // and the darkest background behind them (1 = whole, not fading).
            _val = { frames: __mt_rt()[$ "dev_fade"] ?? [] };
            break;
        case "journal_button":
            var _jm = ANCHOR.get_menu(Menu.Journal);
            var _jb = _jm == undefined ? undefined : _jm[$ "mt_button"];
            _val = { there: _jb != undefined && !_jb.freed };
            if (_val.there && _cmd[$ "look"] != true) { ANCHOR.tap_node(_jb); }
            break;
        case "ui_escape":
            // The Escape key, as the menus and text inputs see it.
            __mt_rt().dev_esc = get_timer();
            mt_dev_input_hook();
            var _eq = __mt_rt()[$ "dev_keys"] ?? [];
            array_push(_eq, { id: InputId.MenuBack, left: 1, first: true });
            __mt_rt().dev_keys = _eq;
            break;
        case "host_setup":
            _val = { password: __mt_rt()[$ "host_setup"] == undefined ? undefined : __mt_rt().host_setup.password };
            break;
        case "ui_type":
            // Answer the open text input, as typing and Confirm would.
            var _in = __mt_rt()[$ "ui_input"];
            if (_in == undefined || _in.close_requested) { throw "no text input open"; }
            _in.name_input.set_text(string(_cmd.text));
            _in.close();
            __mt_rt().ui_input = undefined;
            break;
        case "settings_exit":
            // The way out in the game's Settings, opened from the world.
            ANCHOR.spawn_menu(Menu.Journal).set_active_sub_menu(Menu.Settings);
            ANCHOR.tap_node(ANCHOR.get_menu(Menu.Settings).categories.exit_cat);
            break;
        case "slow":
            // Play as on a slow computer: at least `ms` a frame, up and down by `swing`.
            if (__mt_rt()[$ "dev_slow"] == undefined) { __mt_rt().dev_slow = { ms: 0, swing: 0, last: get_timer(), fps: 60 }; }
            if (is_numeric(_cmd[$ "ms"])) { __mt_rt().dev_slow.ms = _cmd.ms; __mt_rt().dev_slow.swing = _cmd[$ "swing"] ?? 0; }
            _val = { fps: __mt_rt().dev_slow.fps };
            break;
        case "trace":
            // Dump and clear the motion trace.
            mt_ipc_write("dev_trace.json", json_stringify({ trace: _dev.trace }));
            _dev.trace = [];
            break;
        case "quit":
            game_end();
            break;
        default:
            _val = mt_sync_dev_command(_cmd);
            break;
    }
    return _val;
}

// Run the next queued command file, if any (in the world every frame, on
// the title screen from mt_dev_title_loop).
function mt_dev_poll_commands() {
    var _dev = mt_dev_state();
    var _rt = __mt_rt();
    if (_rt.dir == undefined) { return; }
    var _path = _rt.dir + "/dev_cmd_" + string(_dev.cmd_seq) + ".json";
    if (!file_exists(_path)) { return; }
    var _cmd = try_read_json_file(_path, undefined, false);
    _dev.cmd_seq += 1;
    if (!is_struct(_cmd)) { return; }
    var _res = { n: _dev.cmd_seq - 1, ok: true, error: "", value: undefined };
    try {
        _res.value = mt_dev_run(_cmd);
        mt_dev_note("ok " + string(_cmd[$ "cmd"]));
    } catch (_e) {
        _res.ok = false;
        _res.error = string(_e);
        mt_dev_note("FAILED " + string(_cmd[$ "cmd"]) + ": " + string(_e));
        mt_warn("dev command failed: " + string(_e));
    }
    try { mt_ipc_write("dev_res_" + string(_res.n) + ".json", json_stringify(_res)); }
    catch (_e2) { mt_warn("dev result not written: " + string(_e2)); }
}

// MISTRIA_TOGETHER_DEV=title: stay on the title screen and serve commands
// there (the mod's tick does not run until a save is loaded).
function mt_dev_title_loop() {
    var _dev = mt_dev_state();
    var _rt = __mt_rt();
    if (mt_in_world()) { return; }
    try {
        if (_rt.dir != undefined) {
            mt_dev_poll_commands();
            var _idents = [];
            var _keys = Setup.save_manager.manifest.keys();
            for (var _i = 0; _i < array_length(_keys); _i++) {
                array_push(_idents, string(Setup.save_manager.manifest.get(_keys[_i]).game_ident));
            }
            mt_ipc_write("dev_state.json", json_stringify({
                waking: _dev[$ "waking"] == true,
                title: true, in_world: false, online: false, cmd_seq: _dev.cmd_seq,
                log: _dev.log, saves: _idents, notice: mt_farm_state().notice, notice_shown: mt_farm_state().notices_shown, notice_last: mt_farm_state()[$ "notice_last"] ?? "",
                join: mt_farm_state().join != undefined,
            }));
        }
    } catch (_e) {
        mmapi_warn_rate_limited("mt_dev_title", MT_MOD, "dev title loop: " + string(_e));
    }
    new_chain()
        .join(LinkId.Timer, 10)
        .append(LinkId.Function, mt_dev_title_loop);
}

// The skip asked for with `scene_skip`, once the place has stood for a few frames.
function mt_dev_skip_tick() {
    var _dev = mt_dev_state();
    if (_dev[$ "skip_room"] != CURRENT_LOCATION_ID) { _dev.skip_room = CURRENT_LOCATION_ID; _dev.skip_at = __mt_rt().frame + 8; }
    if (_dev[$ "skip"] != true || __mt_rt().frame < _dev.skip_at) { return; }
    _dev.skip = false;
    if (MIST.is_running() && MIST.skip_in_progress != true) { skip_current_cutscene(); }
}

// Each frame after a watched tap (`ui_frames`), also at the title.
function mt_dev_fade_step() {
    var _fade = __mt_rt()[$ "dev_fade"];
    if (_fade == undefined || array_length(_fade) >= 40) { return true; }
    var _shown = 0;
    var _dark = 0;
    for (var _i = 0; _i < ANCHOR.open_menus.count(); _i++) {
        var _m = ANCHOR.open_menus.get(_i);
        if (_m.type != Menu.Popup) { continue; }
        _shown += _m.canvas.get_alpha();
        if (_m.background != undefined) { _dark = max(_dark, _m.background.background.get_alpha() / _m.background.target_alpha); }
    }
    array_push(_fade, [_shown, _dark]);
    return false;
}

function mt_dev_tick() {
    var _dev = mt_dev_state();
    if (!_dev.enabled) { return; }
    var _rt = __mt_rt();
    if (_rt.dir == undefined) { return; }

    // A slow computer: every frame takes at least this long.
    var _slow = _rt[$ "dev_slow"];
    if (_slow != undefined) {
        var _until = _slow.last + 1000 * (_slow.ms + (_slow.swing > 0 ? _slow.swing * sin(_rt.frame / 15) : 0));
        while (_slow.ms > 0 && get_timer() < _until) { }
        _slow.fps = lerp(_slow.fps, 1000000 / max(1, get_timer() - _slow.last), 0.05);
        _slow.last = get_timer();
    }

    if (_dev.move != undefined && instance_exists(obj_ari)) {
        obj_ari.x += _dev.move.dx;
        obj_ari.y += _dev.move.dy;
        _dev.move.frames -= 1;
        if (_dev.move.frames <= 0) { _dev.move = undefined; }
    }

    // Per-frame trace of the first remote player, to measure how smoothly
    // it moves on this side.
    if (array_length(_rt.peer_ids) > 0) {
        var _tp = _rt.peers[$ string(_rt.peer_ids[0])];
        if (_tp != undefined && _tp.inst != undefined && instance_exists(_tp.inst)) {
            array_push(_dev.trace, [_rt.frame, _tp.inst.x, _tp.inst.y, _tp.inst.mt_anim, array_length(_tp.buf),
                _tp.state != undefined ? string(_tp.state[$ "att"]) : "",
                instance_exists(obj_ari) ? obj_ari.par.base_animation() : undefined,
                instance_exists(obj_ari) ? string(mt_players_tool_name(obj_ari.par)) : "-1"]);
            while (array_length(_dev.trace) > 400) { array_delete(_dev.trace, 0, 1); }
        }
    }

    // Every frame: each command a scenario sends waits for this.
    // Every frame: each command a scenario sends waits for this. While a
    // scene or textbox runs, every 6th frame as before: read every frame,
    // the commands that drive a scene (textbox_next, popup_close, ...) run
    // a frame apart and the wedding morning trips the game's textbox assert
    // ("the impossible happened"; child_farmhand failed every time).
    var _slow = false;
    try { _slow = MIST.is_running() || ANCHOR.get_menu(Menu.Textbox) != undefined; } catch (_es) { _slow = false; }
    // Every 2nd frame still trips it with the fixed textbox_next
    // (child_farmhand, 2026-12-11): keep 6.
    if (!_slow || _rt.frame % 6 == 0) { mt_dev_poll_commands(); }
    mt_dev_skip_tick();

    if (_rt.frame % 6 == 0) {
        var _peers = [];
        for (var _i = 0; _i < array_length(_rt.peer_ids); _i++) {
            var _peer = _rt.peers[$ string(_rt.peer_ids[_i])];
            if (_peer == undefined) { continue; }
            var _ghost = undefined;
            if (_peer.inst != undefined && instance_exists(_peer.inst)) {
                _ghost = {
                    x: _peer.inst.x, y: _peer.inst.y,
                    anim: _peer.inst.mt_anim, cardinal: _peer.inst.cardinal,
                    look: _peer.inst.mt_look_key != "",
                    held: (_peer.inst.par.held_sprite == undefined) ? "" : asset_to_string(_peer.inst.par.held_sprite.sprite_index),
                    mount: (_peer.inst.mt_mount == undefined) ? "" : asset_to_string(_peer.inst.mt_mount),
                    glow: _peer.inst.par.blend != undefined,
                    coat: _peer.inst[$ "mt_mount_r"] != undefined && _peer.inst.mt_mount_r[0].animation != undefined,
                    saddle: _peer.inst[$ "mt_mount_r"] != undefined && (_peer.inst.mt_mount_r[1].animation != undefined || _peer.inst.mt_mount_r[3].animation != undefined),
                    bob: (_peer.inst.mt_sample == undefined) ? "" : string(_peer.inst.mt_sample[$ "bs"] ?? ""),
                    puffs: array_length(_peer.inst[$ "mt_puffs"] ?? []),
                    petr: _peer.inst[$ "mt_pet_r"] != undefined && _peer.inst.mt_pet_r.animation != undefined, petlut: (_peer.inst.mt_sample == undefined) ? "" : (_peer.inst.mt_sample[$ "pl"] ?? ""),
                    pet: (_peer.inst.mt_sample == undefined || !is_string(_peer.inst.mt_sample[$ "ps"])) ? "" : _peer.inst.mt_sample.ps,
                };
            }
            array_push(_peers, {
                id: _peer.id, name: _peer.name, loc: _peer.loc, hidden: _peer.hidden, ping: _peer.ping,
                buf: array_length(_peer.buf), has_look: _peer.look != undefined, ghost: _ghost,
            });
        }
        var _state = {
            frame: _rt.frame,
            cmd_seq: _dev.cmd_seq,
            link_alive: _rt.link_alive,
            link_state: _rt.link_state,
            online: _rt.online,
            self_id: _rt.self_id,
            host_id: _rt.host_id,
            in_world: _rt.in_world,
            peers: _peers,
            log: _dev.log,
            fps: fps_average(),
            tick_errors: _rt[$ "tick_errors"] ?? {},
        };
        if (_rt.in_world) {
            // What holds the player, so that a scenario need not ask for it.
            _state.scene = mt_story_state().running;
            // A new farmhand is about to be saved, which holds its game for a moment.
            _state.first_save = mt_farm_first_save_due() && mt_farm_state()[$ "look_due"] != true && ANCHOR.get_menu(Menu.Customization) == undefined;
            _state.text = ANCHOR.get_menu(Menu.Textbox) != undefined;
            _state.name = string(ARI.name);
            _state.loc = mt_location_key();
            _state.x = obj_ari.x;
            _state.y = obj_ari.y;
            _state.clk = CLOCK.time;
            _state.cal = CALENDAR.time;
            _state.weather = WEATHER.weather;
            _state.paused = game_paused();
            _state.traveling = TAXI.is_traveling();
            _state.sync = mt_sync_dev_state();
            // Playtest bridge: where the cursor points, and the camera, to
            // turn room positions into screen positions.
            try {
                _state.mouse = [mouse_x(), mouse_y()];
                _state.mouse_gui = [MOUSE_GUI_X, MOUSE_GUI_Y];
                _state.using_mouse = obj_ari.using_mouse;
                _state.cam = [CAMERA.left(), CAMERA.top(), CAMERA.right(), CAMERA.bottom()];
            } catch (_e) { _state.view_error = string(_e); }
            try { _state.room_name = location_id_to_string(GRID.location_id); } catch (_e) { _state.room_name = ""; }
        }
        _state.night = mt_night_dev_state();
        _state.money = mt_money_dev_state();
        _state.progress = mt_progress_dev_state();
        mt_ipc_write("dev_state.json", json_stringify(_state));
    }
}

// A small coop on the farm with one chicken in it, as building the coop and
// adopting at the shop would (T-a). Each step names itself in an error.
function mt_dev_animal_add(_building = "small_coop") {
    var _step = "farm grid";
    try {
        var _fg = GRIDS[LocationId.Farm];
        _step = "coop prototype";
        var _bid = string_to_object_id(_building);
        var _cp = NODE_PROTOTYPES[_bid];
        _step = "coop placement";
        var _coop = undefined;
        for (var _cy = 16; _cy < _fg.dims.y - 16 && _coop == undefined; _cy += 2) {
            for (var _cx = 16; _cx < _fg.dims.x - 16 && _coop == undefined; _cx += 2) {
                if (can_write_building(_fg, _cx, _cy, _cp, true)) { _coop = _fg.write_node(_cx, _cy, _bid, 0); }
            }
        }
        if (_coop == undefined || _coop[$ "stable"] == undefined) { throw "no room for a coop on the farm"; }
        _step = "chicken variant";
        var _cvs = ANIMAL_PROTOTYPES[AnimalKind.Chicken].variants.keys();
        var _cv = _cvs[0];
        for (var _vi = 0; _vi < array_length(_cvs); _vi++) {
            if (ANIMAL_PROTOTYPES[AnimalKind.Chicken].variants.get(_cvs[_vi]).acquirable) { _cv = _cvs[_vi]; break; }
        }
        _step = "new chicken";
        var _hen = new PlayerAnimal(AnimalKind.Chicken, _cv, Sex.Female);
        _hen.name = "Henrietta";
        _step = "initialize";
        initialize_new_animal_for_ari(_hen);
        _step = "register";
        _coop.stable.register(_hen);
        return { count: get_all_animals().count(), x: _coop.top_left_x, y: _coop.top_left_y, dyn: _coop[$ "dyn_index"] };
    } catch (_e) {
        throw "animal_add, " + _step + ": " + string(_e);
    }
}

// --- world commands and views -----------------------------------------------------

// A cell of the object whose footprint starts at (_x, _y): the top-left cell
// itself is not part of every object (trees).
// X55 dev helpers: the small coop's blueprint and the item that places it.
function mt_dev_site_proto() {
    for (var _b = 0; _b < Blueprint.LEN; _b++) {
        var _p = BLUEPRINT_PROTOTYPES[_b];
        if (_p.building_on_finish != ObjectId.SmallCoop) { continue; }
        for (var _i = 0; _i < ItemId.LEN; _i++) {
            var _bpd = ITEM_PROTOTYPES[_i].blueprint;
            if (_bpd != undefined && _bpd.blueprint == _b) { return { bp: _b, proto: _p, item: _i }; }
        }
    }
    throw "no small coop blueprint";
}

function mt_dev_site_place() {
    var _s = mt_dev_site_proto();
    var _fg = GRIDS[LocationId.Farm];
    for (var _y = 16; _y < _fg.dims.y - 16; _y += 2) {
        for (var _x = 16; _x < _fg.dims.x - 16; _x += 2) {
            if (!write_blueprint_to_location(_fg, _x, _y, _s.bp, item_id_to_string(_s.item))) { continue; }
            for (var _o = 0; _o < array_length(_s.proto.objects); _o++) {
                var _ob = _s.proto.objects[_o];
                if (_ob.object_id != ObjectId.TurnInBox) { continue; }
                var _box = _fg.node_parent[_fg.node_index_for_cell(_x + _ob.pos.x, _y + _ob.pos.y)];
                var _names = struct_get_names(_s.proto.turn_in_box_recipe);
                for (var _k = 0; _k < array_length(_names); _k++) {
                    var _left = _box.inventory.add(real(_names[_k]), _s.proto.turn_in_box_recipe[$ _names[_k]]);
                    if (_left > 0) { throw "the box has no room for the materials"; }
                }
                return { x: _x, y: _y, full: inventory_satisfies_recipe(_s.proto.turn_in_box_recipe, _box.inventory) };
            }
        }
    }
    throw "no room for the site";
}

function mt_dev_site_state() {
    var _s = mt_dev_site_proto();
    var _fg = GRIDS[LocationId.Farm];
    var _sites = 0;
    var _full = 0;
    var _built = 0;
    for (var _i = 0; _i < _fg.node_len; _i++) {
        var _n = _fg.node_parent[_i];
        if (_fg.node_object_id[_i] == ObjectId.TurnInBox && _n != undefined && _n[$ "blueprint_id"] == _s.bp && _n.top_left_x + _n.top_left_y * _fg.dims.x == _i) {
            _sites += 1;
            if (inventory_satisfies_recipe(_s.proto.turn_in_box_recipe, _n.inventory)) { _full += 1; }
        }
        if (_fg.node_object_id[_i] == ObjectId.SmallCoop && _n.top_left_x + _n.top_left_y * _fg.dims.x == _i) { _built += 1; }
    }
    return { sites: _sites, full: _full, coops: _built };
}

function mt_dev_object_cell(_x, _y) {
    var _ni = mt_sync_find_by_root(GRID, _x, _y) ?? GRID.node_index_for_cell(_x, _y);
    if (GRID.node_object_id[_ni] == undefined) {
        throw "no object at " + string(_x) + "," + string(_y);
    }
    return _ni;
}

function mt_sync_dev_command(_cmd) {
    var _val = undefined;
    var _cx = floor(obj_ari.x / MT_CELL);
    var _cy = floor(obj_ari.y / MT_CELL);
    var _x = (_cmd[$ "x"] ?? (_cx + 2));
    var _y = (_cmd[$ "y"] ?? (_cy + 2));
    switch (_cmd[$ "cmd"]) {
        case "till":
            // The hoe: the game's own hoe_node. It only works on dirt, so bare
            // grass is first made dirt (a plain ground write the game saves).
            if (GRID.node_terrain_ground_kind[GRID.node_index_for_cell(_x, _y)] == GroundKind.Grass) {
                // No grass stands on dug ground: the game could not load it again.
                for (var _tix = 0; _tix < 4; _tix++) {
                    var _tin = GRID.node_index_for_cell((_x div 2) * 2 + _tix % 2, (_y div 2) * 2 + _tix div 2);
                    if (object_id_to_object_category(GRID.node_object_id[_tin]) == ObjectCategory.Grass) { erase_object_node(GRID, _tin); }
                }
                GRID.write_ground(_x, _y, GroundKind.Dirt);
            }
            // The tool plays a sound through a "doppel"; a silent stand-in does here.
            _val = { tilled: hoe_node(GRID, _x, _y, { play_good: function(_sfx) {} }) };
            break;
        case "ground":
            // All the ground here: how many cells of each kind, wet or dry, and picture.
            _val = {};
            for (var _gri = 0; _gri < GRID.node_len; _gri++) {
                if (GRID.node_terrain_kind[_gri] == undefined) { continue; }
                var _grk = string(GRID.node_terrain_kind[_gri]) + "/" + string(GRID.node_terrain_ground_kind[_gri]) + "/" + string(GRID.node_terrain_is_watered[_gri]) + "/" + string(GRID.node_terrain_variant[_gri]);
                var _grv = _val[$ _grk] ?? [0, 0];
                _val[$ _grk] = [_grv[0] + 1, (_grv[1] * 31 + _gri) % 1000003];
            }
            break;
        case "shovel":
            // The shovel: the game's own shovel_node.
            _val = { r: shovel_node(GRID, _x, _y, { play_good: function(_sfx) {}, play_bad: function(_sfx, _px, _py) {} }) };
            break;
        case "chat_log":
            _val = { lines: [] };
            var _cl = mt_chat_log();
            for (var _ci = 0; _ci < array_length(_cl); _ci++) { array_push(_val.lines, _cl[_ci].n + ": " + _cl[_ci].m); }
            break;
        case "romance_allowed":
            // Would the game let this player pick a romance choice with Juniper?
            _val = { allowed: mmapi_check_guards("dialogue.romance_prompt_guard", { npc_id: NpcId.Juniper }) != false };
            break;
        case "decor":
            // The wallpaper of the room this player is in, and with `use` a new one is
            // put up as the item does (AriFsm.gml).
            var _dk = location_id_to_string(_cmd[$ "room"] ?? CURRENT_LOCATION_ID);
            if (_cmd[$ "use"] == true) {
                for (var _wi = 0; _wi < array_length(ITEM_PROTOTYPES); _wi++) {
                    var _wp = ITEM_PROTOTYPES[_wi];
                    if (_wp.wallpaper == undefined || _wp.wallpaper == DECOR.wallpapers[$ _dk].wallpaper) { continue; }
                    if (mmapi_check_guards("items.use_guard", new LiveItem(_wp.item_id)) == false) { throw "decor: not allowed"; }
                    DECOR.apply_wallpaper(_wp.wallpaper, _wp.door_mold, true, undefined);
                    break;
                }
            }
            _val = { room: _dk, wallpaper: DECOR.wallpapers[$ _dk].wallpaper };
            break;
        case "adopt":
            // Buy a hen as the adoption menu's last step does; into `w` even when full.
            ANCHOR.spawn_menu(Menu.Adoption);
            var _adm = ANCHOR.get_menu(Menu.Adoption);
            var _adb = find_animal(_cmd.like, true).stable.building.dyn_index;
            var _adl = find_animal(_cmd.like, true);
            var _adc = mt_ranch_price(_adl);
            var _ado = get_all_animals();
            _adm.adopt_animal_to_building(_adb, _adl.kind, Sex.Female, _adl.variant, _adc, _cmd.name);
            _adm.close();
            _val = { cost: _adc, before: _ado.count() };
            break;
        case "animal_list":
            var _all = get_all_animals(true);
            _val = { list: [] };
            for (var _ali = 0; _ali < _all.count(); _ali++) {
                var _aa = _all.get(_ali);
                array_push(_val.list, { idx: _aa.idx, name: string(_aa.name), w: mt_progress_animal_place(_aa), room: _aa[$ "stable"] == undefined ? -1 : _aa.stable.availability() });
            }
            break;
        case "animal_sell":
            // As the sell menu's Yes does (SellAnimalsMenu.gml).
            var _sa = find_animal(_cmd.idx);
            _sa.stable.deregister(_sa);
            if (_sa[$ "instance"] != undefined) { instance_destroy(_sa.instance); }
            ARI.modify_gold(_sa.sell_value());
            break;
        case "ryis_make":
            // A ledger of Ryis' (X47): the hook for new instances fires on it.
            __mt_rt().dev_ryis = instance_create_layer(0, 0, "Instances", obj_ryis_store);
            _val = { made: instance_exists(__mt_rt().dev_ryis) };
            break;
        case "ryis_open":
            var _ry = __mt_rt().dev_ryis;
            _ry.spawn_menu();
            _val = { unlocked: [] };
            for (var _rb = 0; _rb < _ry.mcp.buttons.count(); _rb++) { array_push(_val.unlocked, _ry.mcp.buttons.get(_rb).unlocked == true); }
            _ry.mcp.popup.close();
            break;
        case "ryis_press":
            // Press the n-th option of the ledger's menu, as a player does.
            __mt_rt().dev_ryis.spawn_menu();
            ANCHOR.tap_node(__mt_rt().dev_ryis.mcp.buttons.get(_cmd.n));
            break;
        case "popup_press":
            // Press the n-th button of the open window (0 = the first).
            var _pw = ANCHOR.get_menu(Menu.Popup);
            _val = { open: _pw != undefined, unlocked: false };
            if (_pw == undefined || _pw.buttons.count() <= _cmd.n) { break; }
            _val.unlocked = _pw.buttons.get(_cmd.n).unlocked == true;
            if (_cmd[$ "look"] != true) { ANCHOR.tap_node(_pw.buttons.get(_cmd.n)); }
            break;
        case "house":
            // The house and the farm's size, and what the next step of the house costs.
            var _hn = DECOR.sell_data[min(DECOR.size_upgrade + 1, HomeUpgrade.LEN - 1)];
            _val = mt_house_now();
            _val.gold = _hn.gold_cost;
            _val.items = [];
            for (var _hi = 0; _hi < _hn.requirements.count(); _hi++) {
                var _hr = _hn.requirements.get(_hi);
                array_push(_val.items, { item: item_id_to_string(_hr.item_id), count: _hr.quantity, have: ARI.inventory.item_id_quantity(_hr.item_id) });
            }
            break;
        case "plate_press":
            // Interact with the first building sign in the room (X54).
            if (!instance_exists(obj_farm_plate)) { _val = { found: false }; break; }
            var _pl = instance_find(obj_farm_plate, 0);
            _pl.interactions.get(0).callback();
            _val = { found: true, refused: mt_progress_state()[$ "plate_refused"] ?? 0 };
            break;
        case "rain_spell":
            // Summon Rain, as the spell casts it (X48).
            cast_spell(Spell.SummonRain);
            break;
        case "spell":
            // Any spell by name (`growth`, `fire_breath`, ...), as the spell
            // menu casts it: the game's own cast_spell, if it may be cast here.
            var _sp = undefined;
            switch (_cmd.name) {
                case "growth": _sp = Spell.Growth; break;
                case "fire_breath": _sp = Spell.FireBreath; break;
                case "full_restore": _sp = Spell.FullRestore; break;
                case "summon_rain": _sp = Spell.SummonRain; break;
            }
            if (_sp == undefined) { throw "unknown spell " + string(_cmd.name); }
            // A new character has no mana yet: give it the most it can hold.
            ARI.mana_max = max(ARI.mana_max, 8);   // the dearest spell costs 8
            ARI.mana_current = ARI.mana_max;
            var _spc = can_cast_spell(_sp);
            var _spe = "";
            if (_spc) {
                try { cast_spell(_sp); } catch (_e) {
                    _spe = string(_e);
                    // Where it threw, if this runtime gives a trace.
                    try { _spe += " @ " + string(_e.stacktrace); } catch (_e2) {}
                }
            }
            _val = { cast: _spc, error: _spe };
            break;
        case "water":
            // The watering can: the game's own water_node.
            _val = { watered: water_node(GRID, (_x div 2) * 2, (_y div 2) * 2) };
            break;
        case "put":
            GRID.write_node(_x, _y, string_to_object_id(_cmd.object));
            break;
        case "market":
            // The Saturday market today: open, and how many stalls.
            var _mkn = 0;
            for (var _mki = 0; _mki < NpcId.LEN; _mki++) { if (SATURDAY_MARKET.stalls[_mki]) { _mkn += 1; } }
            // What the Inn sells, by item.
            var _mks = INN_STOCK.fold(List(), function(_a, _v) { _a.copy_from(_v.items); return _a; }).to_array();
            for (var _mkj = 0; _mkj < array_length(_mks); _mkj++) { _mks[_mkj] = item_id_to_string(_mks[_mkj].item_id); }
            array_sort(_mks, true);
            _val = { active: SATURDAY_MARKET.active, stalls: _mkn, day: CALENDAR.day_type() == Day.Saturday, inn: _mks };
            break;
        case "weather_now":
            _val = { w: WEATHER.weather, spell: WEATHER.under_spell == true };
            break;
        case "quest_done":
            // Handed in: every stage is behind it.
            if (QUEST_LOG.active.contains_key(_cmd.id)) { QUEST_LOG.active.get(_cmd.id).current_stage = QUEST_LOG.active.get(_cmd.id).quest.tasks.count(); }
            QUEST_LOG.complete(_cmd.id);
            break;
        case "quest_score":
            _val = { score: ARI.ensure_quest_artifact(_cmd.key).last_score };
            break;
        case "quest_crossed":
            // The quest is handed in while the other's word of its first stage lies unread.
            array_push(mt_story_state().quests, { q: _cmd.id, s: 0 });
            QUEST_LOG.active.get(_cmd.id).current_stage = QUEST_LOG.active.get(_cmd.id).quest.tasks.count();
            QUEST_LOG.complete(_cmd.id);
            break;
        case "quest_stage":
            // The quest goes on by one stage, as when its requirements are met.
            QUEST_LOG.active.get(_cmd.id).progress();
            break;
        case "quest_next":
            // The stage is handed in: what the villager's conversation does.
            var _qnx = QUEST_LOG.active.get(_cmd.id);
            _qnx.handle_progress_output(_qnx.progress());
            break;
        case "story_on":
            // Story mode, which a test farm starts without.
            global.__story_enabled = true;
            break;
        case "story_open":
            // Which of the shared story scenes this player could start now, in the right place.
            _val = { open: [] };
            var _sol = mt_story_scenes();
            for (var _soi = 0; _soi < array_length(_sol); _soi++) {
                var _soc = CUTSCENES.get(_sol[_soi]);
                if (_soc != undefined && !MIST.scene_history.contains(_sol[_soi]) && requirements_pass(_soc.requirements)) { array_push(_val.open, _sol[_soi]); }
            }
            break;
        case "names":
            // Every object (`of`: "object", with its category) or item the game knows.
            _val = { names: [] };
            if (_cmd.of == "object") {
                for (var _nmo = 0; _nmo < ObjectId.LEN; _nmo++) { array_push(_val.names, [object_id_to_string(_nmo), object_id_to_object_category(_nmo)]); }
            } else {
                for (var _nmi = 0; _nmi < ItemId.LEN; _nmi++) { array_push(_val.names, item_id_to_string(_nmi)); }
            }
            break;
        case "clear_field":
            // Nothing on the cells x..x1, y..y1.
            _val = { n: 0 };
            for (var _cfy = _y; _cfy <= _cmd.y1; _cfy++) {
                for (var _cfx = _x; _cfx <= _cmd.x1; _cfx++) {
                    var _cfn = GRID.node_index_for_cell(_cfx, _cfy);
                    if (GRID.node_object_id[_cfn] != undefined) { erase_object_node(GRID, _cfn); _val.n += 1; }
                    if (GRID.node_rug_id[_cfn] != undefined) { erase_rug_node(GRID, _cfn); }
                }
            }
            break;
        case "put_many":
            // `list` of [name, x, y]: which the game placed.
            _val = { placed: [], refused: [] };
            for (var _pmi = 0; _pmi < array_length(_cmd.list); _pmi++) {
                var _pme = _cmd.list[_pmi];
                var _pmn = undefined;
                try { _pmn = GRID.write_node(_pme[1], _pme[2], string_to_object_id(_pme[0])); } catch (_epm) { _pmn = undefined; mt_warn("put " + _pme[0] + ": " + string(_epm)); }
                array_push(_pmn == undefined ? _val.refused : _val.placed, _pme[0]);
            }
            break;
        case "quest_names":
            // The town's requests and the crown's.
            _val = { names: [] };
            var _qnk = QUESTS.keys();
            for (var _qni = 0; _qni < array_length(_qnk); _qni++) {
                var _qnc = QUESTS.get(_qnk[_qni]).category;
                if (_qnc == QuestCategory.Fetch || _qnc == QuestCategory.Crown) { array_push(_val.names, _qnk[_qni]); }
            }
            break;
        case "items_gone":
            // Host: every shared item on the ground is gone, as if somebody took it.
            var _ign = struct_get_names(mt_items_state().live);
            for (var _igi = 0; _igi < array_length(_ign); _igi++) {
                struct_remove(mt_items_state().live, _ign[_igi]);
                struct_remove(mt_items_state().meta, _ign[_igi]);
                mt_items_remove(_ign[_igi]);
                mt_send(MT_TO_ALL, { t: "ix", gid: _ign[_igi], by: -1 });
            }
            break;
        case "drop_many":
            // `list` of item names, one of each, in a field to the right.
            _val = { refused: [] };
            for (var _dmi = 0; _dmi < array_length(_cmd.list); _dmi++) {
                var _dmb = mt_items_all();
                try { drop_item([new LiveItem(string_to_item_id(_cmd.list[_dmi]))], obj_ari.x + 60 + (_dmi % 10) * 24, obj_ari.y - 80 + (_dmi div 10) * 24); }
                catch (_edm) {
                    // A template (a scroll of nothing): half made it would stop the game.
                    array_push(_val.refused, _cmd.list[_dmi]);
                    var _dma = mt_items_all();
                    for (var _dmk = 0; _dmk < array_length(_dma); _dmk++) { if (!array_contains(_dmb, _dma[_dmk])) { instance_destroy(_dma[_dmk]); } }
                }
            }
            break;
        case "quest_boxes":
            // Every quest box in the world; `open` interacts with the first, `take` removes it.
            _val = { boxes: [] };
            for (var _qbl = 0; _qbl < LocationId.LEN; _qbl++) {
                var _qbg = GRIDS[_qbl];
                if (_qbg == undefined || _qbl == LocationId.Dungeon) { continue; }
                for (var _qbi = 0; _qbi < _qbg.node_len; _qbi++) {
                    if (_qbg.node_object_id[_qbi] != ObjectId.TurnInBox) { continue; }
                    var _qbn = _qbg.node_parent[_qbi];
                    if (_qbn.top_left_x != _qbi % _qbg.dims.x || _qbn.top_left_y != _qbi div _qbg.dims.x) { continue; }
                    array_push(_val.boxes, { room: location_id_to_string(_qbl), x: _qbn.top_left_x, y: _qbn.top_left_y, quest: _qbn[$ "quest_id"], here: _qbg == GRID });
                    if (_cmd[$ "open"] == true && _qbg == GRID) { with (_qbn.renderer) { interact(self.node); } }
                    if (_cmd[$ "take"] == true) { erase_object_node(_qbg, _qbi); }
                }
            }
            break;
        case "never_joined":
            mt_farm_state().was_joined = false;
            mt_sync_state().adopted = false;
            break;
        case "farm_fill":
            // A developed farm: `n` objects on free cells, every `chests`th a full chest.
            var _ffn = 0;
            var _ffc = 0;
            for (var _ffy = 6; _ffy < GRID.dims.y - 6 && _ffn < _cmd.n; _ffy += 2) {
                for (var _ffx = 6; _ffx < GRID.dims.x - 6 && _ffn < _cmd.n; _ffx += 2) {
                    var _ffok = abs(_ffx * MT_CELL - obj_ari.x) + abs(_ffy * MT_CELL - obj_ari.y) > 40;
                    for (var _ffo = 0; _ffo < 4 && _ffok; _ffo++) {
                        if (GRID.node_object_id[GRID.node_index_for_cell(_ffx + _ffo % 2, _ffy + _ffo div 2)] != undefined) { _ffok = false; }
                    }
                    if (!_ffok) { continue; }
                    var _ffchest = _ffn % _cmd.chests == 0;
                    var _ffid = string_to_object_id(_ffchest ? _cmd.chest : _cmd.object);
                    GRID.write_node(_ffx, _ffy, _ffid);
                    if (GRID.node_object_id[GRID.node_index_for_cell(_ffx, _ffy)] != _ffid) { continue; }
                    _ffn += 1;
                    if (_ffchest) {
                        _ffc += 1;
                        var _ffinv = GRID.node_parent[GRID.node_index_for_cell(_ffx, _ffy)].inventory;
                        for (var _ffi = 0; _ffi < 25; _ffi++) { _ffinv.add(100 + _ffi, 3); }
                    }
                }
            }
            _val = { objects: _ffn, chests: _ffc };
            break;
        case "sync_times":
            var _sty = mt_sync_state();
            _val = { enter: _sty[$ "enter_us"], worst: _sty[$ "scan_worst_us"], snap: _sty[$ "job_worst_us"], apply: _sty[$ "apply_us"], bytes: _sty[$ "job_bytes"] };
            if (_cmd[$ "clear"] == true) { _sty.scan_worst_us = 0; }
            break;
        case "erase":
            erase_object_node(GRID, mt_dev_object_cell(_x, _y));
            break;
        case "hit":
            var _node = GRID.node_parent[mt_dev_object_cell(_x, _y)];
            _node.hitpoints -= 1;
            break;
        case "throw":
            // Throw what this player holds, as the Throw key does (AriFsm.gml), to the right or `up`.
            obj_ari.cardinal = _cmd[$ "up"] == true ? Cardinal.North : Cardinal.East;
            obj_ari.fsm.blackboard.set("items_thrown", ARI.inventory.slot(ARI.held_item_index).drain());
            obj_ari.fsm.change_state(PlayerState.ThrowItem);
            break;
        case "shake":
            // Something in the crown of the tree rooted at x, y, and it is shaken out.
            var _shn = GRID.node_parent[mt_sync_find_by_root(GRID, _x, _y)];
            _shn.renderer.has_shake_item = true;
            tree_attempt_drop_shake_item(_shn);
            break;
        case "fell":
            // This player's last blow at the object rooted at x, y, with the game's own axe
            // or pick. Nothing if the other player's has already arrived.
            var _fei = mt_sync_find_by_root(GRID, _x, _y);
            _val = { fell: _fei != undefined };
            if (_fei == undefined) { break; }
            var _fen = GRID.node_parent[_fei];
            var _fec = _fen.prototype.category_id;
            var _fet = _fec == ObjectCategory.Tree;
            _fen.hitpoints = 1;
            if (_cmd[$ "young"] == true) { _fen.stage = 1; }     // a sapling: it leaves no stump
            var _fea = _fet || _fec == ObjectCategory.Stump;
            var _few = ITEM_PROTOTYPES[string_to_item_id(_fea ? "axe_mistril" : "pick_axe_mistril")];
            var _fex = _fei % GRID.dims.x;
            var _fey = _fei div GRID.dims.x;
            if (_fet) { _fex = _x + 2; _fey = _y + 3; }
            if (_fea) { chop_node(GRID, _fex, _fey, _few, 0, new TangoDoppel()); }
            else { pick_node(GRID, _fex, _fey, _few, 0, undefined, new TangoDoppel()); }
            break;
        case "tool_targets":
            // X28: how many cells a tool swing at x, y would hit after the mod's tool.targets filter.
            var _tt = mmapi_apply_filters("tool.targets", List(Vec2(_x, _y)), { x: _x, y: _y, range_pattern: 0, cardinal: 0, item: undefined });
            _val = { count: _tt.count() };
            break;
        case "interact":
            // X28: would the object.interact override stop the player using the object at x,y?
            var _inode = GRID.node_parent[mt_dev_object_cell(_x, _y)];
            _val = { vetoed: mt_night_on_interact(_inode) == true };
            break;
        case "erase_then_remote":
            // V16: in one frame, so the scan cannot run in between: a local
            // removal, then somebody else's change is applied next to it.
            erase_object_node(GRID, mt_dev_object_cell(_x, _y));
            var _ref = mt_sync_grid_ref(GRID);
            if (_cmd.remote == "wd") {
                mt_sync_apply_change("wd", { g: _ref, x: _cmd.rx, y: _cmd.ry });
            } else {
                // The soil of the 2x2 block the object stood on changes.
                var _bx = (_x div 2) * 2;
                var _by = (_y div 2) * 2;
                var _wet = GRID.node_terrain_is_watered[GRID.node_index_for_cell(_bx, _by)];
                mt_sync_apply_change("wt", { g: _ref, c: [[_bx, _by, -1, _wet ? 0 : 1]] });
            }
            break;
        case "sig":
            var _sni = GRID.node_index_for_cell(_x, _y);
            var _ss = mt_sync_state();
            mt_dev_note("sig known=" + string(_ss.sigs[$ (string(_x) + ":" + string(_y))] != undefined)
                + " frame=" + string(_ss.sig_frame[$ (string(_x) + ":" + string(_y))])
                + " tracking=" + string(_ss.grid == GRID));
            mt_dev_note("sig " + string_copy(json_stringify(mt_sync_object_data(GRID.node_parent[_sni])), 1, 300));
            break;
        case "hold_progress":
            // Y2: hold this game's incoming progress messages, then apply them in order.
            var _hp = mt_progress_state();
            if (_cmd.on) {
                _hp.dev_held = [];
            } else {
                var _hpl = _hp[$ "dev_held"] ?? [];
                _hp.dev_held = undefined;
                for (var _hpi = 0; _hpi < array_length(_hpl); _hpi++) { mt_progress_on_message(_hpl[_hpi][0], _hpl[_hpi][1], _hpl[_hpi][2]); }
                _val = { released: array_length(_hpl) };
            }
            break;
        case "hold_world":
            var _hs = mt_sync_state();
            if (_cmd.on) {
                _hs.dev_held = [];
            } else {
                var _held = _hs[$ "dev_held"] ?? [];
                _hs.dev_held = undefined;
                for (var _hi = 0; _hi < array_length(_held); _hi++) {
                    mt_sync_on_message(_held[_hi][0], _held[_hi][1], _held[_hi][2]);
                }
                _val = { released: array_length(_held) };
            }
            break;
        case "newday":
            new_day();
            break;
        case "cell":
            var _cni = GRID.node_index_for_cell(_x, _y);
            var _oid = GRID.node_object_id[_cni];
            var _hp = undefined;
            var _tl = "";
            if (_oid != undefined) {
                _hp = GRID.node_parent[_cni][$ "hitpoints"];
                _tl = " root=" + string(GRID.node_parent[_cni].top_left_x) + "," + string(GRID.node_parent[_cni].top_left_y);
            }
            mt_dev_note("cell " + string(_x) + "," + string(_y) + " obj=" + (_oid == undefined ? "none" : object_id_to_string(_oid))
                + " hp=" + string(_hp) + _tl
                + " gk=" + string(GRID.node_terrain_ground_kind[_cni]) + " wet=" + string(GRID.node_terrain_is_watered[_cni]));
            _val = { obj: _oid == undefined ? "" : object_id_to_string(_oid) };
            break;
        case "find":
            // Report the first few objects in the current grid.
            var _found = 0;
            _val = { objects: [] };
            for (var _fi = 0; _fi < GRID.node_len && _found < 12; _fi++) {
                var _fo = GRID.node_object_id[_fi];
                if (_fo == undefined || GRID.node_parent[_fi].top_left_x != _fi % GRID.dims.x || GRID.node_parent[_fi].top_left_y != _fi div GRID.dims.x) { continue; }
                if (_cmd[$ "category"] != undefined && object_id_to_object_category(_fo) != _cmd.category) { continue; }
                mt_dev_note("obj " + object_id_to_string(_fo) + " @" + string(_fi % GRID.dims.x) + "," + string(_fi div GRID.dims.x)
                    + " cat=" + string(object_id_to_object_category(_fo)));
                array_push(_val.objects, { name: object_id_to_string(_fo), x: _fi % GRID.dims.x, y: _fi div GRID.dims.x });
                _found += 1;
            }
            break;
    }
    return _val;
}

// Comparable text for the world: two games that agree about it produce the
// same sorted list. scope "near" = within `radius` cells of the player,
// "grid" = the whole current grid.
function mt_sync_digest(_scope = "near", _radius = 14) {
    var _out = [];
    if (GRID == undefined || !instance_exists(obj_ari)) { return _out; }
    var _cx = floor(obj_ari.x / MT_CELL);
    var _cy = floor(obj_ari.y / MT_CELL);
    var _x0 = 0; var _y0 = 0; var _x1 = GRID.dims.x - 1; var _y1 = GRID.dims.y - 1;
    if (_scope != "grid") {
        _x0 = max(0, _cx - _radius); _x1 = min(_x1, _cx + _radius);
        _y0 = max(0, _cy - _radius); _y1 = min(_y1, _cy + _radius);
    }
    var _seen = {};
    var _gw = GRID.dims.x;
    for (var _yy = _y0; _yy <= _y1; _yy++) {
        for (var _xx = _x0; _xx <= _x1; _xx++) {
            var _ni = _yy * _gw + _xx;
            if ((_xx & 1) == 0 && (_yy & 1) == 0 && (GRID.node_terrain_ground_kind[_ni] == GroundKind.Soil)) {
                array_push(_out, "soil@" + string(_xx) + "," + string(_yy) + (GRID.node_terrain_is_watered[_ni] ? "#wet" : "#dry"));
            }
            if (GRID.node_rug_id[_ni] != undefined) {
                var _rp = GRID.node_rug_parent[_ni];
                var _rkey = "rug" + string(_rp.top_left_x) + "," + string(_rp.top_left_y);
                if (_seen[$ _rkey] == undefined) {
                    _seen[$ _rkey] = true;
                    array_push(_out, "rug:" + object_id_to_string(_rp.object_id) + "@" + string(_rp.top_left_x) + "," + string(_rp.top_left_y));
                }
            }
            if (GRID.node_object_id[_ni] == undefined) { continue; }
            var _p = GRID.node_parent[_ni];
            var _key = string(_p.top_left_x) + "," + string(_p.top_left_y);
            if (_seen[$ _key] != undefined) { continue; }
            _seen[$ _key] = true;
            array_push(_out, object_id_to_string(_p.object_id) + "@" + _key + "#" + string(_p[$ "hitpoints"]) + "/" + string(_p[$ "stage"]));
        }
    }
    array_sort(_out, true);
    return _out;
}

function mt_sync_dev_state() {
    var _s = mt_sync_state();
    return {
        pending: _s.pending[$ "world"] != undefined,
        adopted: _s.adopted,
        applied: _s.applied,
        want: _s.want_snapshot,
        snaps: _s.snap_seq,
        snap_worst_us: _s[$ "job_worst_us"],   // longest frame of the last snapshot built
        sent: _s.sent,
        received: _s.received,
        scan_us: round(_s.scan_us),
        dims: GRID == undefined ? [0, 0] : [GRID.dims.x, GRID.dims.y],
    };
}

// Playtest bridge: game inputs by name.
function mt_dev_escape() {
    var _at = __mt_rt()[$ "dev_esc"];
    __mt_rt().dev_esc = undefined;
    return _at != undefined && get_timer() - _at < 200000;
}

function mt_dev_open_journal() {
    ANCHOR.spawn_menu(Menu.Journal).set_active_sub_menu(Menu.QuestLog);
}

function mt_dev_input_id(_name) {
    switch (string(_name)) {
        case "Up": return InputId.Up;
        case "Down": return InputId.Down;
        case "Left": return InputId.Left;
        case "Right": return InputId.Right;
        case "Interact": return InputId.Interact;
        case "SecondaryInteract": return InputId.SecondaryInteract;
        case "UseTool": return InputId.UseToolRepeated;
        case "UseToolCharged": return InputId.UseToolCharged;
        case "Journal": return InputId.OpenJournal;
        case "Map": return InputId.OpenMapMenu;
        case "Back": return InputId.MenuBack;
        case "ToolbarNext": return InputId.ToolbarIncUp;
        case "ToolbarPrev": return InputId.ToolbarIncDown;
        case "TabRight": return InputId.MenuTabRight;
        case "TabLeft": return InputId.MenuTabLeft;
        case "Jump": return InputId.Jump;
        case "Walk": return InputId.Walk;
        case "Ride": return InputId.Ride;
        case "Spell": return InputId.CastPinnedSpell;
        case "Click": return InputId.LeftMouse;
        case "PickUpOne": return InputId.PickUpOne;
        case "Throw": return InputId.Throw;
        case "RotateLeft": return InputId.RotateLeft;
        case "RotateRight": return InputId.RotateRight;
        case "Slot1": return InputId.SelectToolbarOne;
        case "Slot2": return InputId.SelectToolbarTwo;
        case "Slot3": return InputId.SelectToolbarThree;
        case "Slot4": return InputId.SelectToolbarFour;
        case "Slot5": return InputId.SelectToolbarFive;
        case "Slot6": return InputId.SelectToolbarSix;
        case "Slot7": return InputId.SelectToolbarSeven;
        case "Slot8": return InputId.SelectToolbarEight;
        case "Slot9": return InputId.SelectToolbarNine;
        case "Slot0": return InputId.SelectToolbarZero;
    }
    return undefined;
}

// Wrap INPUT.begin_frame once: after the game reads the real devices, the
// queued inputs are written into the same raw arrays, so every check the game
// makes (pressed, held, released) sees them.
function mt_dev_input_hook() {
    if (INPUT[$ "__mt_begin"] != undefined) { return; }
    INPUT.__mt_begin = INPUT.begin_frame;
    INPUT.begin_frame = method(INPUT, function() {
        self.__mt_begin();
        try { mt_dev_input_apply(); } catch (_e) { mt_dev_note("key: " + string(_e)); }
    });
}

function mt_dev_input_apply() {
    var _q = __mt_rt()[$ "dev_keys"];
    if (_q == undefined || array_length(_q) == 0) { return; }
    for (var _i = array_length(_q) - 1; _i >= 0; _i--) {
        var _k = _q[_i];
        var _group = BINDINGS.bindings[_k.id];
        for (var _b = 0; _b < array_length(_group); _b++) {
            var _bd = _group[_b];
            if (_bd == undefined) { continue; }
            var _arr = undefined;
            var _raw = undefined;
            if (_bd.type == BindingType.Keyboard) { _arr = KEYBOARD_INPUTS; _raw = INPUT.raw_keyboard; }
            else if (_bd.type == BindingType.Mouse) { _arr = MOUSE_BUTTONS; _raw = INPUT.raw_mouse; }
            if (_arr == undefined) { continue; }
            var _idx = array_index(_arr, _bd.keycode);
            if (_idx == undefined || _idx < 0) { continue; }
            if (_k.left > 0) {
                _raw[_idx] = _k.first ? (DigitalStatus.On | DigitalStatus.Pressed) : DigitalStatus.On;
            } else {
                _raw[_idx] = DigitalStatus.Released;
            }
            break;
        }
        _k.first = false;
        _k.left -= 1;
        if (_k.left < 0) { array_delete(_q, _i, 1); }
    }
}

function mt_dev_box(_n) {
    return [_n.cache_bbox_left, _n.cache_bbox_top, _n.cache_bbox_right, _n.cache_bbox_bottom];
}

// Where everything of the open page is, in the menus' own pixels.
function mt_dev_page_boxes(_pg) {
    var _p = ANCHOR.get_menu(Menu.Popup);
    var _out = { id: _pg == undefined ? "" : _pg.id, view: [ANCHOR.screen_canvas.width, ANCHOR.screen_canvas.height], items: [] };
    var _jm = ANCHOR.get_menu(Menu.Journal);
    var _jb = _jm == undefined ? undefined : _jm[$ "mt_button"];
    if (_jb != undefined && !_jb.freed) { _out.journal = mt_dev_box(_jb); }
    if (__mt_rt().title_button != undefined) { _out.title = mt_dev_box(__mt_rt().title_button); }
    if (_p == undefined || _pg == undefined) { return _out; }
    _out.popup = mt_dev_box(_p.backplate);
    if (_p[$ "header"] != undefined) { _out.header = mt_dev_box(_p.header); }
    for (var _i = 0; _i < array_length(_pg.items); _i++) {
        var _n = _pg.items[_i].node;
        if (_n == undefined || _n.freed) { continue; }
        var _it = { label: _pg.items[_i].label, box: mt_dev_box(_n) };
        if (_n == ANCHOR.current_hovered_node) { _out.focus = _it.label; }
        if (_n[$ "text_label"] != undefined) { _it.text = _n.text_label.get_width(); }
        array_push(_out.items, _it);
    }
    return _out;
}

function mt_dev_people(_real) {
    var _names = __mt_rt()[$ "dev_people"];
    if (_names == undefined) { return _real; }
    for (var _i = 0; _i < array_length(_names); _i++) { array_push(_real, { id: 100 + _i, name: _names[_i], ping: 123 }); }
    return _real;
}
