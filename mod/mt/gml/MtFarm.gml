// Mistria Together - MtFarm.gml: farmhand saves and the title-screen Join flow.
// SPDX-License-Identifier: GPL-3.0-or-later
//
// A farm is identified by the host's game identifier (the <ident> in
// saves/game-<ident>-autosave.sav). A farmhand's character is a local save
// with the SAME identifier, tagged by this mod as a farmhand save (a sidecar
// written through MMAPI's modsave). Joining happens from the title screen:
// the companion is asked about the farm ("query"), then the farmhand save is
// continued or created and the game is entered with that identifier. Solo
// saves are never touched.

function mt_farm_state() {
    var _rt = __mt_rt();
    if (_rt[$ "farm"] == undefined) {
        _rt.farm = {
            tag: undefined,        // the loaded save's tag ({ role, farm_id, ... })
            pending: undefined,    // tag for a farmhand save about to be created
            joining: "",           // farm id of the join in progress
            join: undefined,       // { addr, name, polls } while asking a host
            notice: "",            // shown once the title screen is back
            registered: false,
            notices_shown: 0,
            notice_last: "",       // the last notice shown (for the rig)
            // N5 / N7: a farmhand that cannot play with its host
            was_joined: false,     // this world was adopted from the host at least once
            offline_since: -1,     // frame the session was lost while in the world
            host_left: false,      // the companion said the host left
            load_failed: "",       // the host's world could not be loaded (why)
            gone_next: 0,          // frame before which no further notice is shown
            gone_shown: 0,         // notices shown (tests)
        };
    }
    return _rt.farm;
}

function mt_farm_id() {
    return string(Game.unique_identifier);
}

function mt_farm_is_farmhand() {
    var _f = mt_farm_state();
    var _t = is_struct(_f.tag) ? _f.tag : _f.pending;
    return is_struct(_t) && _t[$ "role"] == "farmhand";
}

// The farm this save is tagged for (a farmhand save only), else "".
// This farmhand's permanent id (DESIGN.md section 2), made on first use and
// kept in its tag; "" for anything that is not a farmhand save.
function mt_farm_fhid() {
    var _f = mt_farm_state();
    var _t = is_struct(_f.tag) ? _f.tag : _f.pending;
    if (!is_struct(_t) || _t[$ "role"] != "farmhand") { return ""; }
    if (!is_string(_t[$ "fhid"]) || _t.fhid == "") {
        // Not irandom alone: the game reseeds the generator per farm and day,
        // so two farmhands made the same day would draw the same number.
        _t.fhid = string(floor(date_current_datetime() * 86400000) % 100000000000) + "-"
            + string(get_timer() % 1000000) + "-" + string(irandom(999999));
    }
    return _t.fhid;
}

// W3: every adoption writes a new `adopted_*` copy of the save. Keep the
// newest 3 per save file and delete older ones. The first-join backup
// (named like the save itself) is never touched: it is the only copy of the
// player's original farm. Copies are tracked in backups/index.json (this
// runtime cannot list a folder); copies made before the index are kept.
function mt_farm_prune_backups(_save_name, _new_backup) {
    try {
        var _dir = mmapi_config_dir(MT_MOD) + "/backups";
        var _path = _dir + "/index.json";
        var _index = file_exists(_path) ? try_read_json_file(_path, undefined, false) : undefined;
        if (!is_struct(_index)) { _index = {}; }
        var _list = is_array(_index[$ _save_name]) ? _index[$ _save_name] : [];
        array_push(_list, _new_backup);
        while (array_length(_list) > 3) {
            var _old = _dir + "/" + string(_list[0]);
            if (file_exists(_old)) { file_delete(_old); }
            if (file_exists(_old + ".tag.json")) { file_delete(_old + ".tag.json"); }
            mt_log("removed old save backup " + _old);
            array_delete(_list, 0, 1);
        }
        _index[$ _save_name] = _list;
        save_text_file(_path, json_stringify(_index));
    } catch (_e) {
        mmapi_warn_rate_limited("mt_farm_prune", MT_MOD, "could not prune save backups: " + string(_e));
    }
}

function mt_farm_tag_id() {
    var _f = mt_farm_state();
    var _t = is_struct(_f.tag) ? _f.tag : _f.pending;
    return is_struct(_t) ? string(_t[$ "farm_id"]) : "";
}

function mt_farm_register() {
    var _f = mt_farm_state();
    if (_f.registered) { return; }
    _f.registered = true;
    mmapi_modsave_register(MT_MOD, mt_farm_save_collect, mt_farm_save_apply);
}

// --- the tag in the save's sidecar ------------------------------------------

function mt_farm_save_collect() {
    var _f = mt_farm_state();
    if (mt_is_host()) { mt_farm_ensure_host_tag(); }
    if (!is_struct(_f.tag) && is_struct(_f.pending)) {
        _f.tag = _f.pending;
        _f.pending = undefined;
    }
    if (is_struct(_f.tag)) {
        if (_f.tag[$ "role"] == "farmhand") {
            mt_farm_fhid();                 // a 1.3 farmhand gets its id on its next save
            mt_money_report_now();          // the host's ledger gets our last change
            if (mt_sync_state().adopted) { mt_bag_send(ARI.end_of_day_sequence == true); }
        }
        if (_f.tag[$ "role"] == "host") {
            // The host's tag is a snapshot of the current state, not of the loaded file.
            _f.tag.wallet = mt_money_state().mode;
            _f.tag.farmhands = mt_money_state().ledger;
            _f.tag.bin = mt_money_bin_state();
            _f.tag.couples = _f[$ "couples"] ?? [];     // also when saved while playing alone
            _f.tag.mines_own = _f[$ "mines_pref"] == false;
            _f.tag.bedtime = _f[$ "bed_most"] == true ? "most" : "all";
            _f.tag.rank = _f[$ "rank_separate"] == true ? "separate" : "shared";
            _f.tag.farm_name = string(ARI.farm_name);
            _f.tag.host_name = string(ARI.name);
            _f.tag.banned = mt_farm_banned();
            mt_farm_note_file(_f.tag);
        }
        return _f.tag;
    }
    return undefined;
}

// All saves of a farm share this one tag. Each save file has its own entry with the
// gold that belongs to it, or loading an older one would mix two days' gold.
function mt_farm_note_file(_tag) {
    try {
        if (Game.last_serde_path == undefined) { return; }
        var _now = filename_name(Game.last_serde_path);
        var _old = is_struct(_tag[$ "files"]) ? _tag.files : {};
        var _files = {};
        var _names = struct_get_names(_old);
        for (var _i = 0; _i < array_length(_names); _i++) {
            // Without those whose save was deleted.
            if (file_exists(CONFIG_DIRECTORY + "/saves/" + _names[_i])) { _files[$ _names[_i]] = _old[$ _names[_i]]; }
        }
        // A copy: the ledger goes on changing after this save.
        _files[$ _now] = json_parse(json_stringify({ wallet: _tag.wallet, farmhands: _tag.farmhands, bin: _tag[$ "bin"] ?? {} }));
        _tag.files = _files;
    } catch (_e) {
        mmapi_warn_rate_limited("mt_farm_files", MT_MOD, "could not note the save's gold: " + string(_e));
    }
}

// The tag with the wallet and ledger of the save file at `_path`.
function mt_farm_use_file(_tag, _path) {
    if (!is_struct(_tag) || _tag[$ "role"] != "host" || !is_struct(_tag[$ "files"]) || _path == undefined) { return; }
    var _e = _tag.files[$ filename_name(_path)];
    if (!is_struct(_e) || !is_struct(_e[$ "farmhands"])) { return; }
    _tag.wallet = _e[$ "wallet"] == "shared" ? "shared" : "separate";
    _tag.farmhands = json_parse(json_stringify(_e.farmhands));
    // Who put what into the bin of that save.
    _tag.bin = json_parse(json_stringify(_e[$ "bin"] ?? {}));
}

// A farm hosted for the first time has no tag yet. It is made as soon as the
// farm is online and kept, so that the saves made after hosting stopped still
// record its wallet, farmhands, mines and password.
function mt_farm_ensure_host_tag() {
    var _f = mt_farm_state();
    if (is_struct(_f.tag) || is_struct(_f.pending) || ARI == undefined) { return; }
    _f.tag = { v: 1, role: "host", farm_id: mt_farm_id(), farm_name: string(ARI.farm_name), host_name: string(ARI.name), wallet: mt_money_state().mode, farmhands: mt_money_state().ledger, mines_own: _f[$ "mines_pref"] == false, bedtime: _f[$ "bed_most"] == true ? "most" : "all", rank: _f[$ "rank_separate"] == true ? "separate" : "shared", password: _f[$ "host_password"] ?? "", access: _f[$ "host_access"] ?? "friends", banned: mt_farm_banned() };
}

function mt_farm_save_apply(_data) {
    var _f = mt_farm_state();
    // Adopting a save for the farm being joined (N8): its own sidecar may say
    // something else (this player once hosted a copy of the farm). The
    // farmhand tag of the join wins; a farmhand sidecar (with its id) is kept.
    var _adopting = is_struct(_f.pending) && _f.pending[$ "role"] == "farmhand"
        && _f.joining != "" && string(_f.pending[$ "farm_id"]) == _f.joining;
    if (is_struct(_data) && !(_adopting && _data[$ "role"] != "farmhand")) { _f.tag = _data; }
    else {
        if (is_struct(_data)) { mt_log("adopting: the save's " + string(_data[$ "role"]) + " tag is replaced by a farmhand tag"); }
        _f.tag = _f.pending;
    }
    var _t = _f.tag;
    try { mt_farm_use_file(_t, Game.last_serde_path); }
    catch (_ef) { mt_warn("could not read the save's own gold: " + string(_ef)); }
    var _host_tag = is_struct(_t) && _t[$ "role"] == "host";
    // The host's wallet mode comes back with its farm.
    var _m = mt_money_state();
    _m.mode = (_host_tag && _t[$ "wallet"] == "shared") ? "shared" : "separate";
    // The host's ledger comes back with its farm (DESIGN.md section 6).
    _m.ledger = (_host_tag && is_struct(_t[$ "farmhands"])) ? _t.farmhands : {};
    _m.bin = _host_tag ? _t[$ "bin"] : undefined;
    _m.alone_day = undefined;
    _f.couples = (_host_tag && is_array(_t[$ "couples"])) ? _t.couples : [];
    _f.banned = (_host_tag && is_array(_t[$ "banned"])) ? _t.banned : [];
    // 1.3 kept a farmhand's own gold aside in its tag; the host's ledger replaces it.
    if (is_struct(_f.tag) && _f.tag[$ "personal"] != undefined) { struct_remove(_f.tag, "personal"); }
    _f.pending = undefined;
    // The host's shared-mines switch comes back with its farm.
    // (`mines_own`: the older `mines` was off unless switched on, nobody's choice.)
    _f.mines_pref = !(_host_tag && _t[$ "mines_own"] == true);
    // The town rank is shared unless the host chose separate ranks.
    _f.bed_most = _host_tag && _t[$ "bedtime"] == "most";
    _f.rank_separate = _host_tag && _t[$ "rank"] == "separate";
}

// The tag stored for a farm id on this machine, read without loading it.
function mt_farm_read_tag(_ident) {
    try {
        var _path = mmapi_modsave_file(MT_MOD, string(_ident));
        if (file_exists(_path)) {
            var _data = try_read_json_file(_path, undefined, false);
            if (is_struct(_data)) { return _data; }
            // Damaged (a crash while saving): the copy of the save before, as the game's
            // own loading does. Otherwise hosting would write an empty one over it, and
            // the farmhands' gold and the farm's key would be gone.
            if (file_exists(_path + ".bak")) {
                _data = try_read_json_file(_path + ".bak", undefined, false);
                if (is_struct(_data)) { return _data; }
            }
        }
    } catch (_e) {}
    return undefined;
}

// The local save (manifest key) for a farm id, or undefined.
function mt_farm_find_save(_ident) {
    var _keys = Setup.save_manager.manifest.keys();
    var _best = undefined;
    var _best_time = -1;
    for (var _i = 0; _i < array_length(_keys); _i++) {
        var _b = Setup.save_manager.manifest.get(_keys[_i]);
        if (_b.game_ident != _ident) { continue; }
        var _t = _b.info[$ "last_played"] ?? 0;
        if (_t >= _best_time) { _best = _keys[_i]; _best_time = _t; }
    }
    return _best;
}

// --- join flow (title screen) --------------------------------------------------

// Ask the host about its farm; the rest happens in mt_farm_poll.
function mt_farm_begin_join(_addr, _name = "", _auto = false, _adopt = false) {
    var _f = mt_farm_state();
    _addr = string_trim(string(_addr));
    if (_addr == "") { return; }
    if (_f.join != undefined) {
        mt_ui_toast("Still contacting " + mt_addr_name(_f.join.addr) + "...");
        return;
    }
    _f.join = { addr: _addr, name: _name, auto: _auto, adopt: _adopt, polls: 0, popup: undefined };
    if (!_auto) {
        // Feedback while the host is asked (up to about 13 seconds).
        try {
            _f.join.popup = mt_popup("contacting", "Multiplayer", "Contacting " + mt_addr_name(_addr) + "...", [["Cancel", mt_farm_cancel_join]]);
        } catch (_ep) {}
    }
    var _rt = __mt_rt();
    if (_rt.dir == undefined) { mt_ipc_init(); }
    _rt.control_seq += 1;
    // The answer carries this back: link.json may still hold the previous one.
    var _nonce = irandom(999999999);
    _f.join.nonce = _nonce;
    mt_ipc_write_control(json_stringify({
        seq: _rt.control_seq, nonce: _nonce,
        mode: "query", addr: _addr, port: mt_default_port(), password: mt_join_password(_addr),
    }));
    mt_log("asking " + _addr + " about its farm");
    mt_farm_arm_poll();
}

function mt_farm_close_join_popup(_j) {
    try { if (_j != undefined && _j[$ "popup"] != undefined) { _j.popup.close(); } } catch (_e) {}
}

function mt_farm_cancel_join() {
    var _f = mt_farm_state();
    _f.join = undefined;
}

// The nonce names the join being polled: a cancelled join's timer must not
// carry on as a second poll of the next one (it would halve its timeout).
function mt_farm_arm_poll() {
    var _j = mt_farm_state().join;
    if (_j == undefined) { return; }
    new_chain()
        .join(LinkId.Timer, 20)
        .append(LinkId.Function, mt_farm_poll, [_j.nonce]);
}

// What a player can do about an address that does not answer.
function mt_farm_explain_error(_addr, _err) {
    if (string_pos("over Steam", _err) > 0) {
        return "No answer from " + mt_addr_name(_addr) + " over Steam. Is the farm still open there, and do you both have the same version of Mistria Together?";
    }
    if (string_pos("Steam is not connected", _err) > 0) {
        return "Steam is not connected. Start Steam, wait a few seconds and try again, or join by address.";
    }
    if (string_pos("cannot resolve", _err) > 0) {
        return "No computer called " + _addr + " was found. Check the spelling, or use the IP address.";
    }
    if (string_pos("cannot reach", _err) > 0 || string_pos("no answer", _err) > 0 || string_pos("no reply", _err) > 0) {
        return "Cannot reach " + _addr + ". Is the host playing the farm and hosting it, and is the address right? The host's firewall must let Mistria Together through (port 7777, TCP and UDP), and over the internet the router too.";
    }
    return "Cannot join " + mt_addr_name(_addr) + ": " + _err;
}

function mt_farm_poll(_nonce) {
    var _f = mt_farm_state();
    var _j = _f.join;
    if (_j == undefined || _j.nonce != _nonce) { return; }
    _j.polls += 1;
    try {
        var _link = mt_menu_link();
        if (_link != undefined && _link[$ "info_addr"] == _j.addr && _link[$ "info_nonce"] == _j.nonce) {
            if (is_struct(_link[$ "info"])) {
                _f.join = undefined;
                mt_farm_close_join_popup(_j);
                mt_farm_on_info(_j, _link.info);
                return;
            }
            var _err = _link[$ "info_error"];
            if (is_string(_err) && _err != "") {
                _f.join = undefined;
                mt_farm_close_join_popup(_j);
                if (string_pos("wrong password", _err) > 0) {
                    // Forget it, so the next try asks again.
                    mt_join_password_set(_j.addr, "");
                    mt_popup("wrong_password", "Multiplayer", "Wrong password for " + mt_addr_name(_j.addr) + ". Choose the farm again to type it.", [["OK"]]);
                    return;
                }
                mt_menu_notice("Multiplayer", mt_farm_explain_error(_j.addr, _err));
                return;
            }
        }
    } catch (_e) {
        mmapi_warn_rate_limited("mt_farm_poll", MT_MOD, "join poll failed: " + string(_e));
    }
    // The helper gives up first and says why: after 14 s, or 25 s through Steam, which
    // has to find a way between two computers that never talked.
    if (_j.polls > (string_pos("steam:", _j.addr) == 1 ? 90 : 48)) {
        _f.join = undefined;
        mt_farm_close_join_popup(_j);
        mt_menu_notice("Multiplayer", "No answer from " + mt_addr_name(_j.addr) + ". Is the host in the game and the address right?");
        return;
    }
    mt_farm_arm_poll();
}

function mt_farm_on_info(_j, _info) {
    if (string_digits(string(_info[$ "farm_id"] ?? "")) == "") {
        mt_menu_notice("Multiplayer", "The host sent a farm id this game cannot use, so you cannot join. Check that you both run the same version.");
        return;
    }
    // Check the host before anything is created: version, password and room.
    var _hp = _info[$ "game_proto"];
    if (is_numeric(_hp) && _hp != MT_PROTO) {
        mt_menu_notice("Multiplayer", "The host runs version " + string(_info[$ "mod_version"] ?? "?") + " of Mistria Together and you run " + MT_VERSION + ". Everyone needs the same version. To update: run the new package's installer, press Install in MOMI, then start the game again.");
        return;
    }
    if (_info[$ "locked"] == true && mt_join_password(_j.addr) == "") {
        // A locked farm asks for its password then and there; the next query
        // brings it, and the host checks it before anything is created.
        __mt_rt().pending_join = { addr: _j.addr, label: mt_addr_name(_j.addr) };
        mt_text_input("Password for " + mt_ui_fit(mt_addr_name(_j.addr), 20), "", 64, mt_mp_password_entered, [], mt_mp_open, ["join"]);
        return;
    }
    var _ident = real(string_digits(string(_info.farm_id)));
    var _path = mt_farm_find_save(_ident);
    var _tag = mt_farm_read_tag(_ident);
    var _is_ours = is_struct(_tag) && _tag[$ "role"] == "farmhand" && string(_tag[$ "farm_id"]) == string(_info.farm_id);
    if (_path != undefined && !_is_ours) {
        // Automated joins (the test rig) are refused unless they ask to adopt.
        if (_j.auto && _j[$ "adopt"] == true) { mt_farm_adopt_save(_j.addr, _info, _path); return; }
        if (_j.auto) {
            mt_menu_notice("Multiplayer", "You already have a save of your own with this farm's id, so it cannot be used for joining. Your save was not touched.");
            return;
        }
        // The farmhand mark lives next to the save, not in it: a save that travelled
        // without it (cloud sync, a copied folder) looks like a solo save of this
        // farm. Let the player say it is their farmhand, after a backup.
        mt_popup("adopt_ask", "Use this save?", "A save with this farm's id is on this computer but is not marked as a farmhand. Only continue if it is your own farmhand: the host's world replaces its world (a backup is kept).", [
            ["Cancel", mt_mp_open, ["join"]], ["Use it", mt_farm_adopt_save, [_j.addr, _info, _path]],
        ]);
        return;
    }
    if (_path != undefined) {
        if (_j.auto) { mt_farm_enter_continue(_j.addr, _info, _path); return; }
        // A locked session does not tell strangers its names before the password is checked.
        var _fname = string(_info.farm_name);
        var _hname = string(_info.host_name);
        mt_popup("farmhand_step", _fname != "" ? _fname : "Private farm", _hname != "" ? _hname + " is playing." : "Join this farm?", [
            ["Cancel", mt_mp_open, ["join"]], ["Continue as " + mt_ui_fit(mt_farm_save_name(_path), 12), mt_farm_enter_continue, [_j.addr, _info, _path]],
        ]);
        return;
    }
    if (_j.auto) { mt_farm_enter_create(_j.addr, _info, _j.name != "" ? _j.name : "Farmhand"); return; }
    var _fn = string(_info.farm_name);
    var _hn = string(_info.host_name);
    mt_popup("farmhand_step", _fn != "" ? _fn : "Private farm", (_hn != "" ? _hn + " is playing. " : "") + "You have no farmhand here yet.", [
        ["Cancel", mt_mp_open, ["join"]], ["Create farmhand", mt_farm_ask_name, [_j.addr, _info]],
    ]);
}

// The character name of a local save (for "Continue as <name>").
function mt_farm_save_name(_path) {
    try {
        var _data = Setup.load_menu_data;
        for (var _i = 0; _i < _data.count(); _i++) {
            var _h = _data.get(_i);
            if (_h[$ "path"] == _path) { return string(_h.name); }
        }
    } catch (_e) {}
    return "your farmhand";
}

function mt_farm_ask_name(_addr, _info) {
    var _f = mt_farm_state();
    _f.ask = { addr: _addr, info: _info };
    mt_text_input("Name your farmhand", "", 16, mt_farm_name_entered, [], mt_mp_open, ["join"]);
}

function mt_farm_name_entered(_name) {
    var _f = mt_farm_state();
    _name = string_trim(string(_name));
    if (_f[$ "ask"] == undefined) { return; }
    if (_name == "") {
        mt_menu_notice("Multiplayer", "A farmhand needs a name. Choose Join again and type one.");
        _f.ask = undefined;
        return;
    }
    var _ask = _f.ask;
    _f.ask = undefined;
    mt_farm_enter_create(_ask.addr, _ask.info, _name);
}

function mt_farm_close_title() {
    try {
        var _menu = ANCHOR.get_menu(Menu.Title);
        if (_menu != undefined) { _menu.close(); }
    } catch (_e) {}
}

function mt_farm_enter_create(_addr, _info, _name) {
    var _f = mt_farm_state();
    mt_farm_close_title();
    if (_f[$ "story_prev"] == undefined) {
        _f.story_prev = variable_global_exists("__story_enabled") ? global.__story_enabled : true;
    }
    global.__story_enabled = false;     // world progress follows the host
    var _preset = create_default_player_animation_assets();
    // Give each farmhand their own colours, derived from the name.
    var _n = 0;
    for (var _c = 1; _c <= string_length(_name); _c++) { _n += ord(string_char_at(_name, _c)); }
    for (var _i = 1; _i < _preset.assets.count(); _i++) {
        var _asset = _preset.assets.get(_i);
        _asset.lut_index = 1 + ((_asset.lut_index + _n * 7) % 12);
    }
    _preset.skin_tone = _n % 6;
    var _state = LoadState.New({
        name: _name,
        farm_name: string(_info.farm_name),
        pronouns: default_pronouns(),
        presets: List(_preset),
        preset_index_selected: 0,
        birthday: DEFAULT_ARI_BIRTHDAY,
    });
    _state.game_ident = real(string_digits(string(_info.farm_id)));
    _f.pending = { v: 1, role: "farmhand", farm_id: string(_info.farm_id), farm_name: string(_info.farm_name), host_name: string(_info.host_name) };
    mt_farm_fhid();
    _f.joining = string(_info.farm_id);
    mt_menu_set("join", _addr);
    mt_log("creating farmhand " + _name + " for farm " + _f.joining);
    Setup.enter_game(_state);
}

// Mark an unmarked save as this farm's farmhand and continue with it. The host's
// world will replace the save's world, so a dedicated backup is made first; if
// that fails, nothing is changed.
function mt_farm_adopt_save(_addr, _info, _path) {
    var _f = mt_farm_state();
    mt_log("adopting the unmarked save for farm " + string(_info.farm_id));
    try {
        var _src = exact_save_path(real(string_digits(string(_info.farm_id))), false);
        if (file_exists(_src)) {
            var _dir = mmapi_config_dir(MT_MOD) + "/backups";
            if (!directory_exists(_dir)) { directory_create(_dir); }
            var _dest = _dir + "/adopted_" + string(irandom(999999999)) + "_" + filename_name(_src);
            file_copy(_src, _dest);   // returns nothing in this runtime: check the file itself
            if (!file_exists(_dest)) {
                mt_warn("adopt: could not copy " + string(_src) + " to " + string(_dest));
                mt_menu_notice("Multiplayer", "Could not back up the save, so nothing was changed.");
                return;
            }
            mt_log("backed up " + _src + " to " + _dest + " before adopting it as a farmhand save");
            // A farm once hosted here: its farmhands' gold and its key are in the tag.
            var _tag = mt_farm_read_tag(_info.farm_id);
            if (is_struct(_tag)) {
                save_text_file(_dest + ".tag.json", json_stringify(_tag));
                if (!file_exists(_dest + ".tag.json")) {
                    mt_menu_notice("Multiplayer", "Could not back up the save, so nothing was changed.");
                    return;
                }
            }
            mt_farm_prune_backups(filename_name(_src), filename_name(_dest));
        }
    } catch (_e) {
        mt_warn("adopt: backup failed: " + string(_e));
        mt_menu_notice("Multiplayer", "Could not back up the save, so nothing was changed.");
        return;
    }
    // The pending tag becomes the save's tag when it loads.
    _f.pending = { v: 1, role: "farmhand", farm_id: string(_info.farm_id), farm_name: string(_info.farm_name), host_name: string(_info.host_name) };
    mt_farm_enter_continue(_addr, _info, _path);
}

function mt_farm_enter_continue(_addr, _info, _path) {
    var _f = mt_farm_state();
    mt_farm_close_title();
    var _bundle = Setup.save_manager.manifest.get(_path);
    var _state = LoadState.Load(_bundle);
    patch_save(_state.loader);
    _f.joining = string(_info.farm_id);
    mt_menu_set("join", _addr);
    mt_log("continuing farmhand save for farm " + _f.joining);
    Setup.enter_game(_state);
}

// --- refusals ----------------------------------------------------------------------

// A brand-new farmhand starts with default looks: offer the game's own
// character creation once the player exists (it cannot run at the title).
function mt_farm_offer_customization() {
    var _f = mt_farm_state();
    if (!is_struct(_f.pending) || _f.pending[$ "role"] != "farmhand" || _f[$ "customized"] == true) { return; }
    _f.customized = true;
    // Test rig only: scenarios that are not about character creation skip it.
    if (environment_get_variable("MISTRIA_TOGETHER_DEV_CUSTOMIZE") == "0") { return; }
    _f.look_due = true;
    new_chain()
        .join(LinkId.Timer, 150)
        .append(LinkId.Function, mt_farm_open_customization);
}

// A new farmhand is saved once as soon as the farm is in and its look is chosen. The next
// save is that of the first night: a game that ends before would cost the character.
// It holds the game for a moment, so it comes right with the loading.
function mt_farm_first_save_due() {
    var _f = mt_farm_state();
    return _f[$ "first_saved"] != true && is_struct(_f.pending) && _f.pending[$ "role"] == "farmhand";
}

function mt_farm_tick_first_save() {
    var _f = mt_farm_state();
    var _now = __mt_rt().frame;
    if (!mt_farm_first_save_due() || !mt_sync_state().adopted || _now < (_f[$ "first_next"] ?? 0)) { return; }
    if (_f[$ "look_due"] == true || ANCHOR.get_menu(Menu.Customization) != undefined) { return; }
    _f.first_next = _now + 30;
    if (mt_farm_save_leaving()) { _f.first_saved = true; }
}

function mt_farm_open_customization() {
    mt_farm_state().look_due = false;
    try {
        if (!mt_in_world() || ANCHOR.get_menu(Menu.Customization) != undefined) { return; }
        var _preset = ARI.presets.first();
        start_character_creation(_preset, function() { mt_log("farmhand look chosen"); });
    } catch (_e) {
        mmapi_warn_rate_limited("mt_farm_custom", MT_MOD, "could not open character creation: " + string(_e));
    }
}

// First frame in a world: a farmhand save can only be played through Join.
function mt_farm_on_world_entered() {
    var _f = mt_farm_state();
    mt_farm_offer_customization();
    mt_host_apply_next();
    if (mt_farm_is_farmhand() && _f.joining != mt_farm_tag_id()) {
        _f.notice = "This save belongs to another player's farm. Join that farm from the Multiplayer menu to play it.";
        mt_log("farmhand save loaded outside a join: back to the title");
        try { Game.exit_to_menu(); } catch (_e) { mmapi_warn_rate_limited("mt_farm_exit", MT_MOD, "could not leave: " + string(_e)); }
    }
}

// Back at the title: forget the loaded save's tag, show any pending notice.
function mt_farm_on_title() {
    mt_night_keep_lost(false);
    var _f = mt_farm_state();
    _f.tag = undefined;
    _f.pending = undefined;
    _f.customized = false;
    _f.look_due = false;
    _f.first_saved = false;
    _f.first_next = 0;
    if (_f[$ "story_prev"] != undefined) {
        // A solo game started later must not inherit the farmhand's no-prologue setting.
        global.__story_enabled = _f.story_prev;
        _f.story_prev = undefined;
    }
    _f.joining = "";
    _f.was_joined = false;
    _f.first_since = -1;
    _f.offline_since = -1;
    _f.host_left = false;
    _f.load_failed = "";
    _f.gone_next = 0;
    // What belongs to one farm must not reach the next one played in this run:
    // a New Game loads no sidecar that would overwrite it (S1).
    _f.mines_pref = true;
    _f.rank_separate = false;
    _f.bed_most = false;
    _f.couples = [];
    _f.banned = [];
    _f.sent_away = undefined;
    _f.host_password = "";
    _f.host_access = undefined;
    struct_remove(__mt_rt(), "money");
    __mt_rt().rank_owed = undefined;
    __mt_rt().rank_got = undefined;
    __mt_rt().tree_got = undefined;
    var _of_farm = ["bag", "wed_ours", "naming", "lying", "woke_side", "seal_owed", "house_owed", "house_done", "room_again", "stamina_left", "scroll_away"];
    for (var _i = 0; _i < array_length(_of_farm); _i++) {
        if (struct_exists(__mt_rt(), _of_farm[_i])) { struct_remove(__mt_rt(), _of_farm[_i]); }
    }
    mt_log("title entered, notice pending: " + string(_f.notice != ""));
    if (_f.notice != "") {
        new_chain()
            .join(LinkId.Timer, 90)
            .append(LinkId.Function, mt_farm_show_notice);
    }
}

function mt_farm_show_notice() {
    var _f = mt_farm_state();
    mt_log("showing notice: " + string(_f.notice));
    if (_f.notice == "") { return; }
    // Already in the next farm: it is about the last one.
    if (mt_in_world()) { _f.notice = ""; return; }
    mt_menu_notice("Multiplayer", _f.notice);
    _f.notice_last = _f.notice;
    _f.notice = "";
    _f.notices_shown += 1;
}

// A farmhand cannot play without the host: stop the session and go back to the
// title, where the notice is shown.
// A farmhand that goes back to the title keeps its day: the host's world and
// ledger already have what it took and spent. Only while the host's world is in
// and no night or scene is half done. True if it was saved.
function mt_farm_save_leaving() {
    try {
        if (!mt_in_world() || !mt_farm_is_farmhand() || !__mt_rt().online || !mt_sync_state().adopted) { return false; }
        if (MIST.is_running() || ANCHOR.get_menu(Menu.Eod) != undefined || ARI.end_of_day_status != undefined) { return false; }
        ARI.save_position = player_wake_position();
        save_game(exact_save_path(Game.unique_identifier, false));
        // What was just picked up too: the next join takes the bag the host has.
        mt_bag_send();
        mt_ipc_flush();
        mt_log("saved the farmhand");
        return true;
    } catch (_e) {
        mt_warn("could not save before leaving: " + string(_e));
    }
    return false;
}

// The bedside diary: the game would write a second file, which no join looks for.
function mt_farm_diary_save() {
    if (mt_farm_save_leaving()) { create_save_notification(); }
    else { mt_ui_toast("Not saved: the host's farm is out of reach."); }
}

// "Exit to desktop" ends the game at once, so a farmhand is saved when the way out
// in the game's Settings opens.
function mt_farm_tick_exit_page() {
    var _f = mt_farm_state();
    var _menu = ANCHOR.get_menu(Menu.Settings);
    var _exit = _menu != undefined && _menu[$ "active_page"] == "exit";
    var _was = _f[$ "exit_page"] == true;
    _f.exit_page = _exit;
    if (_exit && !_was) { mt_farm_save_leaving(); }
}

// The game's own way to the main menu saves a farmhand too.
function mt_farm_wrap_exit() {
    // Game is made anew for each save that is entered; the title clears the mark
    // (a new instance can compare equal to the old one).
    var _rt = __mt_rt();
    if (_rt[$ "exit_wrapped"] == true) { return; }
    _rt.exit_wrapped = true;
    _rt.exit_real = Game.exit_to_menu;
    Game.exit_to_menu = method(Game, function() {
        // Leave has saved already and switched the mode off.
        if (__mt_rt()[$ "menu_mode"] != "off") { mt_farm_save_leaving(); }
        try { mt_ipc_flush(); } catch (_ef) {}
        __mt_rt().exit_real();
    });
}

function mt_farm_leave(_notice) {
    var _f = mt_farm_state();
    _f.notice = _notice;
    mt_menu_set("off");
    if (!mt_in_world()) { return; }
    try { Game.exit_to_menu(); } catch (_e) { mmapi_warn_rate_limited("mt_farm_exit", MT_MOD, "could not leave: " + string(_e)); }
}

// --- kicked and banned (DESIGN.md section 10) ---------------------------------------

// Names this player's computer, so that a banned player does not come back as a new
// farmhand. A random number, kept in the settings; it says nothing about anybody.
function mt_farm_player_id() {
    var _c = mt_config();
    if (_c.player_id == "") {
        _c.player_id = string(floor(date_current_datetime() * 86400000) % 100000000000) + "-"
            + string(get_timer() % 1000000) + "-" + string(irandom(999999));
        mt_menu_save_config();
    }
    return _c.player_id;
}

// Host: who may never come back, [{ fh, pid, name }].
function mt_farm_banned() {
    var _f = mt_farm_state();
    if (!is_array(_f[$ "banned"])) { _f.banned = []; }
    return _f.banned;
}

// Whether the entry `_b` means the farmhand `_fh` or the computer `_pid`.
function mt_farm_ban_is(_b, _fh, _pid) {
    if (!is_struct(_b)) { return false; }
    return (_fh != "" && _b[$ "fh"] == _fh) || (_pid != "" && _b[$ "pid"] == _pid);
}

function mt_farm_is_banned(_fh, _pid) {
    var _list = mt_farm_banned();
    for (var _i = 0; _i < array_length(_list); _i++) { if (mt_farm_ban_is(_list[_i], _fh, _pid)) { return true; } }
    return false;
}

// Host: a player said hello. True if it is a banned one, which is sent away again.
function mt_farm_refuses(_peer, _d) {
    if (!mt_is_host()) { return false; }
    _peer.pid = is_string(_d[$ "pid"]) ? string_copy(_d.pid, 1, 40) : "";
    var _fh = is_string(_d[$ "fh"]) ? string_copy(_d.fh, 1, 40) : "";
    if (!mt_farm_is_banned(_fh, _peer.pid)) { return false; }
    if (_peer[$ "refused"] != true) { mt_log("player " + string(_peer.id) + " is banned from this farm; refused"); }
    _peer.refused = true;
    mt_farm_tell_out(_peer, true);
    return true;
}

// Host: tell a player to go. One whose game does not is left out after five seconds.
function mt_farm_tell_out(_peer, _ban) {
    mt_send(_peer.id, { t: "ko", b: _ban ? 1 : 0 });
    if (_peer[$ "out_at"] == undefined) { _peer.out_at = __mt_rt().frame + 300; }
}

// Host, per frame.
function mt_farm_tick_out() {
    if (!mt_is_host()) { return; }
    var _rt = __mt_rt();
    for (var _i = array_length(_rt.peer_ids) - 1; _i >= 0; _i--) {
        var _peer = mt_peer(_rt.peer_ids[_i]);
        if (_peer != undefined && _peer[$ "out_at"] != undefined && _rt.frame >= _peer.out_at) { mt_net_left(_peer.id); }
    }
}

// Host: `_who` = { id, name, fh, pid } of a player in the session.
function mt_farm_kick(_who, _ban) {
    if (!mt_is_host()) { return; }
    if (_ban && (_who.fh != "" || _who.pid != "") && !mt_farm_is_banned(_who.fh, _who.pid)) {
        array_push(mt_farm_banned(), { fh: _who.fh, pid: _who.pid, name: _who.name });
        mt_farm_bans_into_save();
    }
    mt_log((_ban ? "banned " : "kicked ") + "player " + string(_who.id));
    // Gone meanwhile, or the number is somebody else's by now.
    var _peer = mt_peer(_who.id);
    if (_peer != undefined && (_peer[$ "fhkey"] ?? "") == _who.fh) { mt_farm_tell_out(_peer, _ban); }
}

function mt_farm_unban(_index) {
    var _list = mt_farm_banned();
    if (_index < 0 || _index >= array_length(_list)) { return; }
    array_delete(_list, _index, 1);
    mt_farm_bans_into_save();
}

// At once, not with the next save: a host that quits without sleeping still means it.
function mt_farm_bans_into_save() {
    var _tag = mt_farm_read_tag(mt_farm_id());
    if (!is_struct(_tag) || _tag[$ "role"] != "host") { return; }
    _tag.banned = mt_farm_banned();
    save_text_file(mmapi_modsave_file(MT_MOD, string(mt_farm_id())), json_stringify(_tag));
}

// Guest: the host sent this player away.
function mt_farm_sent_away(_ban) {
    var _f = mt_farm_state();
    if (!mt_farm_is_farmhand() || _f[$ "sent_away"] != undefined) { return; }
    _f.sent_away = _ban ? "The host has banned you from this farm." : "The host has removed you from the farm. You can join again.";
    mt_money_report_now();
    // In a scene or at the summary it cannot leave yet, but the others do not wait for it.
    if (!mt_farm_tick_sent_away()) { mt_menu_set("off"); }
}

// Per frame. True once it is on its way to the title.
function mt_farm_tick_sent_away() {
    var _f = mt_farm_state();
    if (_f[$ "sent_away"] == undefined) { return false; }
    if (!mt_in_world() || MIST.is_running() || TAXI.is_traveling() || ANCHOR.get_menu(Menu.Eod) != undefined) { return false; }
    var _text = _f.sent_away;
    _f.sent_away = undefined;
    mt_farm_save_leaving();
    mt_farm_leave(_text);
    return true;
}

// Per frame: a farmhand whose join was refused for good (wrong password, full
// session, other version) goes back to the title instead of standing in an
// empty world.
function mt_farm_tick_fatal() {
    var _rt = __mt_rt();
    if (_rt.online || _rt.link_state != "error" || !mt_in_world() || !mt_farm_is_farmhand()) { return; }
    var _d = string(_rt.link_detail);
    if (string_pos("wrong password", _d) > 0 || string_pos("session is full", _d) > 0 || string_pos("version mismatch", _d) > 0) {
        mt_log("join refused for good: " + _d);
        if (string_pos("wrong password", _d) > 0) { mt_join_password_set(_rt[$ "join_addr"] ?? "", ""); }
        // A full session can free up a slot a minute later (N14).
        var _later = string_pos("session is full", _d) > 0 ? " Try again later, when someone has left." : "";
        mt_farm_leave("The host refused you: " + _d + "." + _later);
    }
}

// Per frame (N5, N7). DESIGN.md section 2: a farmhand is only played while
// joined. When the host goes away, or its world cannot be loaded, the player
// is told that nothing is saved and is offered the way back to the title.
function mt_farm_tick_offline() {
    var _rt = __mt_rt();
    var _f = mt_farm_state();
    if (!mt_in_world() || !mt_farm_is_farmhand()) { return; }
    if (_rt.online && mt_sync_state().adopted) {
        _f.was_joined = true;
        _f.offline_since = -1;
        _f.first_since = -1;
        _f.host_left = false;
        _f.gone_next = 0;
        _f.host_name = mt_peer_name(_rt.host_id);
        // Back: a notice that nothing is saved is no longer true.
        if (_f[$ "offline_popup"] != undefined) {
            try { if (ANCHOR.get_menu(Menu.Popup) == _f.offline_popup) { _f.offline_popup.close(); } } catch (_ep) {}
            _f.offline_popup = undefined;
        }
        return;
    }
    if (_rt.frame < _f.gone_next || ANCHOR.get_menu(Menu.Popup) != undefined) { return; }
    if (_f.load_failed != "") {
        mt_farm_offline_popup(_f.load_failed, false);
        _f.gone_next = _rt.frame + 600;
        return;
    }
    if (_rt[$ "menu_mode"] == "off") { _f.offline_since = -1; _f.first_since = -1; return; }     // the player's choice
    if (!_f.was_joined) {
        // Joining for the first time: this is not the host's farm yet. Parts of
        // it arriving count as progress, however slow the line.
        if ((_f[$ "first_since"] ?? -1) < 0 || _rt.frame - (mt_sync_state()[$ "coming_frame"] ?? -100000) < 300) { _f.first_since = _rt.frame; }
        if (_rt.frame - _f.first_since < (_rt.online ? 90 : 30) * 60) { return; }
        mt_farm_offline_popup(_rt.link_alive ? "Could not get the host's farm yet. Nothing you do now is saved." : mt_farm_helper_text(), true);
        _f.gone_next = _rt.frame + 2 * 60 * 60;
        return;
    }
    if (_rt.online) { _f.offline_since = -1; return; }      // back, waiting for the world
    if (_f.offline_since < 0) { _f.offline_since = _rt.frame; }
    if (!_f.host_left && _rt.frame - _f.offline_since < 30 * 60) { return; }
    // Closed by the host: nothing to wait for. If they host again meanwhile, the game is
    // back on the farm and the popup closes by itself.
    if (_f.host_left && _rt.link_alive) { mt_farm_offline_popup(string(_f[$ "host_name"] ?? "The host") + " closed the farm. You can join again when they are back.", false, true); }
    else { mt_farm_offline_popup(_rt.link_alive ? "The farm cannot be reached. Nothing you do now is saved." : mt_farm_helper_text(), true); }
    _f.gone_next = _rt.frame + 2 * 60 * 60;     // ask again after two minutes of waiting
}

function mt_farm_helper_text() {
    return "The Mistria Together helper on this computer stopped. It starts again by itself; if not, run its installer. Nothing you do now is saved.";
}

function mt_farm_offline_popup(_text, _can_wait, _can_return = _can_wait) {
    var _f = mt_farm_state();
    _f.gone_shown += 1;
    mt_log("offline notice: " + _text);
    try {
        // The first button is what Escape does.
        var _buttons = [["Main menu", mt_farm_back_to_title]];
        if (_can_wait) { array_insert(_buttons, 0, ["Keep waiting", mt_farm_keep_waiting]); }
        var _p = mt_popup("connection_lost", _can_return ? "Connection lost" : "Multiplayer", _text, _buttons);
        _f.offline_popup = _can_return ? _p : undefined;
    } catch (_e) {
        mmapi_warn_rate_limited("mt_farm_offline", MT_MOD, "could not show the offline notice: " + string(_e));
    }
}

function mt_farm_back_to_title(_unused = 0) {
    mt_farm_leave("");
}

function mt_farm_keep_waiting(_unused = 0) {
    mt_farm_state().gone_next = __mt_rt().frame + 2 * 60 * 60;
}

// The host's world failed to load this many times in a row: stop asking (N7).
function mt_farm_world_unloadable(_where) {
    var _f = mt_farm_state();
    _f.load_failed = "Could not load the host's farm (" + _where + "). The host may run a different version of Fields of Mistria or other mods. Nothing you do now is saved.";
    _f.gone_next = 0;
}

// The host refused this farmhand: another game is playing it right now (R7).
function mt_farm_already_playing() {
    var _f = mt_farm_state();
    _f.load_failed = "This farmhand is already playing on this farm from another game. If your game just crashed, wait a minute and join again. Nothing you do now is saved.";
    _f.gone_next = 0;
    mt_log("this farmhand is already playing; leaving the session");
    mt_menu_set("off");
}

// The host's hello names its farm; it must be the farm this save belongs to.
// And since a relay lets anyone host a farm id that is free, it must also be the
// host that started this farm: its tag has a secret key that a farmhand pins at
// the first join and expects from then on (X44).
function mt_farm_check_host(_fid, _hk) {
    var _f = mt_farm_state();
    if (!mt_farm_is_farmhand() || !is_string(_fid)) { return; }
    if (_fid != mt_farm_tag_id()) {
        mt_log("this farmhand belongs to another farm; disconnecting");
        mt_farm_leave("You joined a different farm than this character belongs to. Disconnected.");
        return;
    }
    var _t = is_struct(_f.tag) ? _f.tag : _f.pending;
    if (!is_struct(_t) || !is_string(_hk) || _hk == "") { return; }   // an older host sends no key
    if (!is_string(_t[$ "hk"]) || _t.hk == "") { _t.hk = _hk; return; }
    if (_t.hk != _hk) {
        mt_log("the host's key is not the one this farm was joined with; disconnecting");
        mt_farm_leave("This is not the player who started this farm. Disconnected.");
    }
}

// Host: the farm's secret, made once and kept in the host tag.
function mt_farm_host_key() {
    if (!mt_is_host()) { return ""; }
    var _f = mt_farm_state();
    mt_farm_ensure_host_tag();
    if (!is_struct(_f.tag) || _f.tag[$ "role"] != "host") { return ""; }
    if (!is_string(_f.tag[$ "hk"]) || _f.tag.hk == "") {
        _f.tag.hk = string(floor(date_current_datetime() * 86400000) % 100000000000) + "-"
            + string(get_timer() % 1000000) + "-" + string(irandom(999999999)) + "-" + string(irandom(999999999));
    }
    return _f.tag.hk;
}

// True when this machine may be a guest: a farmhand save of the farm being joined.
function mt_farm_may_guest() {
    var _f = mt_farm_state();
    return mt_farm_is_farmhand() && _f.joining != "" && _f.joining == mt_farm_tag_id();
}

// The save guard: a farmhand's save is only written once the host's world has
// been adopted (before that the game holds an empty world).
function mt_farm_save_guard() {
    if (!mt_farm_is_farmhand()) {
        // Last line of defence: a guest's solo save never receives the host's world.
        return (mt_is_guest() && mt_sync_state().adopted) ? false : undefined;
    }
    return mt_sync_state().adopted ? undefined : false;
}
