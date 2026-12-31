// Mistria Together - MtStory.gml: the town's life together.
// SPDX-License-Identifier: GPL-3.0-or-later
//
// Three things that follow the farm (DESIGN section 3):
// - Villagers: every game runs them by the shared clock, and with the host's
//   schedule for each (`vs`), so they are in the same place.
// - Quests: the story's, the town's and the request board's have one progress.
//   A quest that moves on in one game moves on in all (`qs`). Its items go to the
//   players who were there, what the story needs (mt_story_needed) to everyone; gold
//   and renown are counted once when they are shared. The board itself is the host's
//   (`rb`). Heart quests, festivals and the fishing and bug challenges stay each
//   player's own.
// - The story: whoever comes to a story scene first starts it for everyone in the
//   same place (`st`). It plays in each game with that player's own character. The
//   others get what came of it once it is over (`sr`). A newcomer takes over where
//   the farm is (`qa`), without the scenes and rewards before.

function mt_story_state() {
    var _rt = __mt_rt();
    if (_rt[$ "story"] == undefined) {
        _rt.story = { due: [], quests: [], known: undefined, waiting: undefined, ready: false, running: "", idle: 0,
            schedules: undefined, tried: {}, busy: {}, busy_sent: {}, sent_vs: "", sent_rb: "", sent_fa: "",
            due_at: {}, away: {}, results: [], last: "" };
    }
    return _rt.story;
}

function mt_story_reset() { __mt_rt().story = undefined; }

// The scenes everyone sees. Left out: the opening, the pet's (the host's pet)
// and the arena's (part of a mine floor).
function mt_story_scenes() {
    static _list = ["adeline_quest_board", "farm_introduction", "find_the_weathervane", "find_the_weathervane_setup",
        "cop_some_ore", "do_a_bro_a_favor", "jos_cooking_class", "somethings_bugging_me", "stinky_stamina_potion", "tea_with_hayden",
        "crafting_tutorial", "museum_donation_wanted", "reveal_mistmare", "the_unusual_tree_pt_1", "the_unusual_tree_pt_2", "unlock_pq_ne",
        "break_earth_seal", "break_fire_seal", "break_water_seal", "break_ruins_seal_pt_1", "break_ruins_seal_pt_2", "break_ruins_seal_pt_3",
        "caldarus_recovery", "delivering_the_sealing_scroll", "procuring_the_sealing_scroll",
        "dragon_tablet_pt_1", "dragon_tablet_pt_2", "dragon_tablet_pt_3", "dragon_tablet_pt_4",
        "earth_seal", "fire_seal", "water_seal", "post_earth_seal", "post_water_seal", "priestess_quarters_pt_1", "priestess_quarters_pt_2",
        "stone_refinery_pt_1", "stone_refinery_pt_2", "translating_the_earth_tablet", "translating_the_fire_tablet", "translating_the_water_tablet",
        "unlocking_the_mines_pt_1", "unlocking_the_mines_pt_2",
        "apiaries_and_terrariums", "lost_and_found", "mistril_rank", "repair_haydens_barn_pt_1", "repair_haydens_barn_pt_2",
        "repair_the_beach_bridge_pt_1", "repair_the_beach_bridge_pt_2", "repair_the_bell_tower_pt_1", "repair_the_bell_tower_pt_2",
        "repair_the_bridge_pt_1", "repair_the_bridge_pt_2", "repair_the_general_store_pt_1", "repair_the_general_store_pt_2",
        "repair_the_inn_pt_1", "repair_the_inn_pt_2", "repair_the_mill_pt_1", "repair_the_mill_pt_2", "repair_the_summit_stairs",
        "replenishing_mistrias_food_reserves_1", "replenishing_mistrias_food_reserves_2_pt_1", "replenishing_mistrias_food_reserves_2_pt_2",
        "upgrade_the_carpenters_shop_pt_1", "upgrade_the_carpenters_shop_pt_2", "upgrade_the_saturday_market", "upgrade_the_saturday_market_plaza"];
    return _list;
}

function mt_story_seen_list() {
    var _all = mt_story_scenes();
    var _out = [];
    for (var _i = 0; _i < array_length(_all); _i++) {
        if (MIST.scene_history.contains(_all[_i])) { array_push(_out, _all[_i]); }
    }
    return _out;
}

// A scene of the farm's past: seen, with what the player keeps
// of it, a spell and the mana for it.
function mt_story_mark_seen(_id) {
    if (!is_string(_id) || !array_contains(mt_story_scenes(), _id) || MIST.scene_history.contains(_id)) { return; }
    var _s = mt_story_state();
    if (_s.running == _id || array_contains(_s.due, _id)) { return; }       // it plays here too
    MIST.scene_history.insert(_id);
    T2R.write("cutscene_seen_" + _id, 1.0);
    if (_id == "the_unusual_tree_pt_2") { T2R.write("caldarus_has_met", true); }
    var _c = CUTSCENES.get(_id);
    if (_c == undefined) { return; }
    if (_c.spell_to_unlock != undefined) { ARI.learn_spell(_c.spell_to_unlock); }
    if (_c.mana_to_set != undefined && ARI.mana_max < _c.mana_to_set) {
        ARI.mana_max = _c.mana_to_set;
        ARI.set_mana(_c.mana_to_set);
    }
}

// The place this player counts as being in: during a scene, where it began.
function mt_story_place() {
    if (MIST != undefined && MIST.is_running() && MIST.player_location_position_start != undefined) {
        var _at = MIST.player_location_position_start.location_id;
        if (GRID == undefined || GRID.location_id != _at) { return string(_at); }
    }
    return mt_location_key();
}

// Whether a player at `_place` (undefined: wherever) has this one beside it.
function mt_story_beside(_place) { return !is_string(_place) || _place == "" || _place == mt_story_place(); }

// A scene the others played while this player was elsewhere: what it leaves behind.
function mt_story_scene_result(_s, _r) {
    var _id = _r.i;
    struct_remove(_s.away, _id);
    mt_story_mark_seen(_id);
    mt_story_apply_facts(_r.f);
    var _c = CUTSCENES.get(_id);
    if (_c == undefined) { return; }
    trigger_scene_object_removals(_id);
    for (var _i = 0; _i < array_length(_c.heart_level_changes); _i++) {
        var _h = _c.heart_level_changes[_i];
        if (NPCS[_h.npc_id].heart_level() < _h.heart_level) { NPCS[_h.npc_id].set_heart_level(_h.heart_level); }
    }
    if (_id == "upgrade_the_saturday_market_plaza") {
        spawn_prios_on_map(GRIDS[LocationId.Town], location_id_to_gm_room(LocationId.Town), "PriorityObjectsPlazaFixed", spawn_priority_object);
        fix_plaza_footsteps();
    }
    var _give = mt_story_gifts([_id], {});
    if (_s[$ "gifts"] == undefined) { _s.gifts = []; }
    for (var _g = 0; _g < array_length(_give); _g++) { array_push(_s.gifts, _give[_g]); }
    mt_log("story: " + _id + " played without this player");
}

// --- each frame --------------------------------------------------------------

function mt_story_tick() {
    var _rt = __mt_rt();
    if (!_rt.online || !mt_in_world() || MIST == undefined || QUEST_LOG == undefined) { return; }
    var _s = mt_story_state();
    mt_story_guard_start();
    if (!_s.ready) {
        if (mt_is_host()) { _s.ready = true; }
        else if (_s.waiting != undefined && mt_sync_state().adopted && !MIST.is_running()) {
            mt_story_take_over(_s.waiting);
            _s.waiting = undefined;
            _s.ready = true;
            // Begun while the farm was loading: not those that were part of it.
            for (var _i = array_length(_s.due) - 1; _i >= 0; _i--) { if (MIST.scene_history.contains(_s.due[_i])) { array_delete(_s.due, _i, 1); } }
        }
        if (!_s.ready) { return; }
        _s.known = mt_story_quest_map();
    }
    mt_story_give_gifts(_s);
    mt_story_scene_tick(_s);
    if (_rt.frame % 20 == 9 && _s.idle > 20) { mt_story_quest_tick(_s); }
    if (_rt.frame % 60 == 14) { mt_story_town_tick(_s); }
    if (_rt.frame % 15 == 4) { mt_story_seal_tick(_s); }
    mt_story_seal_close();
    if (_rt.frame % 6 == 2) { mt_story_busy_tick(_s); }
}

// --- scenes ------------------------------------------------------------------

function mt_story_scene_tick(_s) {
    if (MIST.is_running()) {
        _s.idle = 0;
        var _id = MIST.active_cutscene == undefined ? "" : MIST.active_cutscene.id;
        if (_id == _s.running) { return; }
        mt_story_scene_over(_s);
        _s.running = _id;
        struct_remove(_s.away, _id);
        // A scene of the night plays in every game by itself.
        if (array_contains(mt_story_scenes(), _id) && _s[$ "joined"] != _id && !MIST.active_cutscene.when_sleeping) {
            var _st = { t: "st", i: _id };
            if (_s[$ "for_all"] != _id) { _st.w = mt_story_place(); }
            mt_send(MT_TO_ALL, _st);
        }
        for (var _i = array_length(_s.due) - 1; _i >= 0; _i--) { if (_s.due[_i] == _id) { array_delete(_s.due, _i, 1); } }
        return;
    }
    mt_story_scene_over(_s);
    _s.running = "";
    _s.idle += 1;
    if (_s.idle > 20 && array_length(_s.results) > 0 && ARI.end_of_day_status == undefined && instance_exists(obj_ari) && !TAXI.is_traveling()) {
        var _r = _s.results[0];
        array_delete(_s.results, 0, 1);
        if (_s.away[$ _r.i] == true) { mt_story_scene_result(_s, _r); }
    }
    if (array_length(_s.due) == 0) { return; }
    // Going to bed: it plays the next morning, so nobody misses what it gives.
    if (ARI.end_of_day_status != undefined) { return; }
    // When the player is free. Not out of the mines: the trip would be lost.
    if (_s.idle < 30 || !instance_exists(obj_ari) || TAXI.is_traveling() || game_paused() || ANCHOR.get_menu(Menu.Textbox) != undefined
        || ANCHOR.get_menu(Menu.Popup) != undefined || GRID == undefined) { return; }
    var _next = _s.due[0];
    if (!mt_story_beside(_s.due_at[$ _next])) {
        // Gone before it could start here.
        array_delete(_s.due, 0, 1);
        _s.away[$ _next] = true;
        return;
    }
    if (GRID.location_id == LocationId.Dungeon) { return; }
    array_delete(_s.due, 0, 1);
    _s.joined = _next;
    _s.idle = 0;
    MIST.request_scene(_next);
    if (_s[$ "seal_scene"] == _next) {
        MIST.arbitrary_quest_to_progress = QUEST_LOG.active.get(fiddle_get("seals/" + _s.seal_name + "/quest"));
        _s.joined = undefined;      // begun here: the others are told, wherever they are
        _s.for_all = _next;
        _s.seal_scene = undefined;
    }
}

// The scene that ran here has just ended: those who were not there get what came of it.
function mt_story_scene_over(_s) {
    if (_s.running == "") { return; }
    _s.last = _s.running;
    var _c = CUTSCENES.get(_s.running);
    if (_c == undefined || _c.when_sleeping || !array_contains(mt_story_scenes(), _s.running) || !MIST.scene_history.contains(_s.running)) { return; }
    mt_send(MT_TO_ALL, { t: "sr", i: _s.running, f: mt_story_facts() });
}

// --- quests --------------------------------------------------------------------

function mt_story_quest_shared(_q) {
    var _quest = QUESTS.get(_q);
    if (_quest == undefined) { return false; }
    if (_quest.category != QuestCategory.Story && _quest.category != QuestCategory.Crown && _quest.category != QuestCategory.Fetch) { return false; }
    return string_pos("festival", _q) == 0;
}

// { quest: stage, or -1 once done }.
function mt_story_quest_map() {
    var _out = {};
    var _a = QUEST_LOG.active.keys();
    for (var _i = 0; _i < array_length(_a); _i++) {
        if (mt_story_quest_shared(_a[_i])) { _out[$ _a[_i]] = QUEST_LOG.active.get(_a[_i]).current_stage; }
    }
    var _d = QUEST_LOG.completed.keys();
    for (var _k = 0; _k < array_length(_d); _k++) {
        if (mt_story_quest_shared(_d[_k]) && _out[$ _d[_k]] == undefined) { _out[$ _d[_k]] = -1; }
    }
    return _out;
}

// A letter read late, or a scene that plays in both games, starts its quest once more:
// a shared one that is going on or done stays as it is.
function mt_story_guard_start() {
    if (QUEST_LOG[$ "__mt_start"] != undefined) { return; }
    QUEST_LOG.__mt_start = QUEST_LOG.start;
    QUEST_LOG.start = method(QUEST_LOG, function(_q, _stage = 0) {
        if (__mt_rt().online && mt_story_quest_shared(_q) && (active.contains_key(_q) || completed.contains(_q))) { return false; }
        return __mt_start(_q, _stage);
    });
}

function mt_story_quest_tick(_s) {
    // The board's and the journal's window count on what they show.
    var _reading = ANCHOR.get_menu(Menu.QuestLog) != undefined;
    // What the others did, once no scene that does the same is on its way here.
    if (!_reading && array_length(_s.due) == 0 && array_length(_s.quests) > 0) {
        var _todo = _s.quests;
        _s.quests = [];
        for (var _i = 0; _i < array_length(_todo); _i++) {
            var _before = mt_story_quest_map()[$ _todo[_i].q];
            try { mt_story_quest_set(_todo[_i].q, _todo[_i].s, true, _todo[_i][$ "there"] != false); }
            catch (_e) { mmapi_warn_rate_limited("mt_story_quest", MT_MOD, "quest " + string(_todo[_i].q) + ": " + string(_e)); }
            // Not this player's doing: not sent on. Where this game was further already,
            // nothing changed, and what the player did meanwhile is still to be sent.
            var _after = mt_story_quest_map()[$ _todo[_i].q];
            if (_after != _before) { _s.known[$ _todo[_i].q] = _after; }
        }
    }
    var _now = mt_story_quest_map();
    var _names = struct_get_names(_now);
    for (var _n = 0; _n < array_length(_names); _n++) {
        var _name = _names[_n];
        if (_now[$ _name] != _s.known[$ _name]) {
            var _qs = { t: "qs", q: _name, s: _now[$ _name], w: mt_story_place() };
            if (_s.idle < 120 && _s.last != "") { _qs.i = _s.last; }     // it came of this scene
            mt_send(MT_TO_ALL, _qs);
        }
    }
    _s.known = _now;
    // Everyone had a key to the priestess' door. Used now: another would open it again.
    if (_now[$ "find_the_magic_key"] == -1 && ARI.inventory.item_id_quantity(ItemId.MagicKey) > 0) { ARI.inventory.remove(ItemId.MagicKey); }
    if (mt_is_host()) {
        var _board = REQUEST_BOARD == undefined ? [] : REQUEST_BOARD.to_array();
        // Each day anew: every game makes a board of its own overnight.
        var _key = string(CALENDAR.time) + json_stringify(_board);
        if (_key != _s.sent_rb) {
            _s.sent_rb = _key;
            mt_send(MT_TO_ALL, { t: "rb", c: CALENDAR.time, l: _board });
        }
    } else if (!_reading && _s[$ "board"] != undefined && _s.board.c == CALENDAR.time) {
        // Not before this game has made its own of that day, which would replace it.
        mt_story_apply_board(_s.board.l);
        _s.board = undefined;
    }
}

function mt_story_off_board(_q) {
    if (REQUEST_BOARD == undefined) { return; }
    var _n = REQUEST_BOARD.find_lazy(_q);
    if (_n != undefined) { REQUEST_BOARD.remove(_n); }
}

// Bring a quest to a stage (-1 = done). Never back. With `_reward`, this player
// gets what the stages passed give, except what the farm has once: gold in a
// shared purse, renown in a shared rank, and the next quest (it is told itself). Who was
// not `_there` gets only what the story needs.
function mt_story_quest_set(_q, _stage, _reward, _there = true) {
    if (!mt_story_quest_shared(_q) || QUEST_LOG.completed.contains(_q)) { return; }
    var _quest = QUESTS.get(_q);
    var _active = QUEST_LOG.active.get(_q);
    var _name = local_get(_quest.name);
    if (_active != undefined && _stage >= 0 && _active.current_stage >= _stage) { return; }
    var _was = _active == undefined ? 0 : _active.current_stage;
    var _fresh = _active == undefined;
    var _to = _stage < 0 ? _quest.tasks.count() : min(_stage, _quest.tasks.count() - 1);
    var _old = _active;
    _active = new ActiveQuest(_quest, _q, _to);
    if (!_fresh) {
        // An open hand-in window or conversation still has the old one: it does nothing now.
        _active.blackboard = _old.blackboard;
        _old.progress = function() { return undefined; };
    }
    if (_reward) {
        for (var _i = _was; _i < _to; _i++) { grant_quest_rewards(mt_story_rewards(_quest.tasks.get(_i).reward_list, _there)); }
    }
    mt_story_off_board(_q);
    if (_stage < 0) {
        QUEST_LOG.active.insert(_q, _active);
        var _before = ARI.pending_renown_entries.count();
        QUEST_LOG.complete(_q);
        if (mt_story_rank_shared() || !_reward || !_there) {
            while (ARI.pending_renown_entries.count() > _before) { ARI.pending_renown_entries.pop(); }
        }
        if (_reward) {
            grant_quest_rewards(mt_story_rewards(_quest.reward_list, _there));
            mt_log("quest done together: " + _name);
        }
        if (_q == "the_dragonsworn_tablet") {
            // Whoever read the tablet learned these from the talk about it.
            var _forged = [ItemId.DragonForgedFang, ItemId.DragonForgedHorn, ItemId.DragonForgedCore, ItemId.DragonForgedPowder];
            for (var _k = 0; _k < 4; _k++) { if (!ARI.recipe_unlocks[_forged[_k]]) { ARI.unlock_recipe(_forged[_k], _reward); } }
        }
        return;
    }
    T2R.write(format("quest_{}_in_progress", _q), true);
    T2R.write(format("quest_{}_complete", _q), false);
    if (_fresh) { T2R.write("quest_last_started_at_time", CLOCK.time); }
    QUEST_LOG.active.insert(_q, _active);
    mt_items_quest_boxes();         // a box that came with the world gets its quest's name first
    _active.initialize_requirements_on_task(_to);
    if (_reward && _q == "find_the_magic_key" && _to == 5) {
        // Whoever has the only key may stay away: one for each.
        var _st = mt_story_state();
        if (_st[$ "gifts"] == undefined) { _st.gifts = []; }
        array_push(_st.gifts, [ItemId.MagicKey, 1]);
    }
    if (_reward) { mt_log((_fresh ? "new quest: " : "quest goes on: ") + _name); }
}

// Nobody can go on in the story without it: tools, and the scroll for the fire seal
// for as long as that is closed.
function mt_story_needed(_item) {
    if (ITEM_PROTOTYPES[_item][$ "tool_type"] != undefined) { return true; }
    return _item == ItemId.SealingScroll && !QUEST_LOG.completed.contains("breaking_the_fire_seal");
}

// What a character gets at the start and from the story's first quests, its tools
// above all. A farmhand that comes later has missed those scenes, so it gets the
// things here: once each, and no tool of a kind it already has.
function mt_story_gifts(_scenes, _quests) {
    var _out = [];
    for (var _i = 0; _i < array_length(_scenes); _i++) {
        var _c = CUTSCENES.get(_scenes[_i]);
        if (_c == undefined) { continue; }
        for (var _g = 0; _g < array_length(_c.given_items); _g++) {
            var _it = _c.given_items[_g];
            // The seeds of the first day too.
            if (_scenes[_i] == "farm_introduction" || mt_story_needed(_it.item_id)) { array_push(_out, [_it.item_id, _it.quantity]); }
        }
    }
    if (_quests[$ "find_the_magic_key"] == 5) { array_push(_out, [ItemId.MagicKey, 1]); }
    var _names = struct_get_names(_quests);
    for (var _q = 0; _q < array_length(_names); _q++) {
        var _quest = _quests[$ _names[_q]] == -1 ? QUESTS.get(_names[_q]) : undefined;
        if (_quest == undefined) { continue; }
        for (var _r = 0; _r < _quest.reward_list.count(); _r++) {
            var _w = _quest.reward_list.get(_r);
            if (_w.type == QuestRewardType.Item && mt_story_needed(_w.item)) { array_push(_out, [_w.item, _w.amount]); }
        }
    }
    return _out;
}

function mt_story_has_tool(_type) {
    for (var _i = 0; _i < ARI.inventory.size(); _i++) {
        var _item = ARI.inventory.slot(_i).item;
        if (_item != undefined && _item.prototype[$ "tool_type"] == _type) { return true; }
    }
    return false;
}

// Not before the bag is the one of this farm (MtBag.gml), which would replace them.
function mt_story_give_gifts(_s) {
    if (_s[$ "gifts"] == undefined || !mt_bag_state().ok || game_paused()) { return; }
    var _l = _s.gifts;
    _s.gifts = undefined;
    for (var _i = 0; _i < array_length(_l); _i++) {
        var _id = _l[_i][0];
        var _type = ITEM_PROTOTYPES[_id][$ "tool_type"];
        if (ARI.items_acquired[_id] || (_type != undefined && mt_story_has_tool(_type))) { continue; }
        ARI.give_item(_id, _l[_i][1], false, false, false);
        mt_log("story: given what it missed, " + item_id_to_string(_id));
    }
}

// Whether the farm has one town rank (a guest knows it from the host).
function mt_story_rank_shared() {
    return mt_is_host() ? mt_progress_rank_shared() : mt_story_state()[$ "one_rank"] != false;
}

function mt_story_rewards(_list, _there = true) {
    var _out = List();
    for (var _i = 0; _i < _list.count(); _i++) {
        var _r = _list.get(_i);
        if (_r.type == QuestRewardType.Quest) { continue; }
        if (!_there && (_r.type != QuestRewardType.Item || !mt_story_needed(_r.item))) { continue; }
        if (_r.type == QuestRewardType.Gold && mt_money_shared()) { continue; }
        if (_r.type == QuestRewardType.Renown && mt_story_rank_shared()) { continue; }
        _out.push(_r);
    }
    return _out;
}

// --- a newcomer ------------------------------------------------------------------

function mt_story_facts() {
    var _names = ["caldarus_is_human", "caldarus_seridia_town", "caldarus_home"];
    var _out = {};
    for (var _i = 0; _i < array_length(_names); _i++) {
        var _v = T2R.read(_names[_i]);
        if (_v != undefined) { _out[$ _names[_i]] = _v; }
    }
    return _out;
}

function mt_story_apply_facts(_f) {
    if (!is_struct(_f)) { return; }
    var _names = ["caldarus_is_human", "caldarus_seridia_town", "caldarus_home"];
    for (var _i = 0; _i < array_length(_names); _i++) {
        var _v = _f[$ _names[_i]];
        if (_v != undefined && T2R.read(_names[_i]) != _v) { T2R.write(_names[_i], _v); }
    }
}

// Host: where the farm is.
function mt_story_send_all(_to) {
    if (!mt_is_host() || MIST == undefined || QUEST_LOG == undefined) { return; }
    var _s = mt_story_state();
    mt_send(_to, { t: "qa", q: mt_story_quest_map(), sc: mt_story_seen_list(), f: mt_story_facts(), e: global.__story_enabled ? 1 : 0, r: mt_progress_rank_shared() ? 1 : 0,
        b: REQUEST_BOARD == undefined ? [] : REQUEST_BOARD.to_array(), se: mt_story_seals() });
    mt_send(_to, { t: "vs", c: CALENDAR.time, l: mt_story_schedules() });
    mt_send(_to, { t: "va", c: CALENDAR.time, l: _s.busy_sent });
}

function mt_story_take_over(_d) {
    mt_story_state().one_rank = _d[$ "r"] == 1;
    var _sc = is_array(_d[$ "sc"]) ? _d.sc : [];
    for (var _i = 0; _i < array_length(_sc); _i++) { mt_story_mark_seen(_sc[_i]); }
    // The opening is the host's.
    var _own = ["prologue", "day_zero"];
    for (var _o = 0; _o < array_length(_own); _o++) { if (!MIST.scene_history.contains(_own[_o])) { MIST.scene_history.insert(_own[_o]); } }
    var _q = is_struct(_d[$ "q"]) ? _d.q : {};
    var _names = struct_get_names(_q);
    for (var _n = 0; _n < array_length(_names); _n++) {
        try { if (is_numeric(_q[$ _names[_n]])) { mt_story_quest_set(_names[_n], _q[$ _names[_n]], false); } }
        catch (_e) { mmapi_warn_rate_limited("mt_story_join", MT_MOD, "quest " + string(_names[_n]) + ": " + string(_e)); }
    }
    mt_story_state().gifts = mt_story_gifts(mt_story_seen_list(), _q);
    mt_story_apply_facts(_d[$ "f"]);
    mt_story_apply_board(_d[$ "b"]);
    mt_story_seals_take(_d[$ "se"]);
    var _f = mt_farm_state();
    if (_f[$ "story_prev"] == undefined) { _f.story_prev = global.__story_enabled; }
    global.__story_enabled = _d[$ "e"] == 1;
    mt_log("story: taken over from the host, " + string(array_length(_sc)) + " scenes, " + string(array_length(_names)) + " quests");
}

function mt_story_apply_board(_l) {
    if (!is_array(_l)) { return; }
    var _out = List();
    for (var _i = 0; _i < min(200, array_length(_l)); _i++) {
        var _q = _l[_i];
        if (is_string(_q) && QUESTS.get(_q) != undefined && !QUEST_LOG.completed.contains(_q) && !QUEST_LOG.active.contains_key(_q)) { _out.push(_q); }
    }
    REQUEST_BOARD = _out;
}

// --- villagers ---------------------------------------------------------------------

// The host's schedule of each villager who lives in town.
function mt_story_schedules() {
    var _out = {};
    for (var _i = 0; _i < NpcId.LEN; _i++) {
        if (NPCS[_i].is_roommate()) { continue; }
        var _name = T2R.schedule_name(_i);
        if (is_string(_name)) { _out[$ string(_i)] = _name; }
    }
    return _out;
}

function mt_story_town_tick(_s) {
    // The pet is the host's: its first scene, a dream, is never this night's here.
    // (Having seen the second one is what makes a pet, so it cannot count as seen.)
    if (!mt_is_host() && !MIST.scenes_played_today.contains("pet_dream")) { MIST.scenes_played_today.insert("pet_dream"); }
    if (MIST.is_running() || !mt_night_active() || ARI.end_of_day_status != undefined) { return; }
    if (mt_is_host()) {
        if (_s[$ "busy_day"] != CALENDAR.time) { _s.busy_day = CALENDAR.time; _s.busy_sent = {}; }
        var _l = mt_story_schedules();
        var _key = string(CALENDAR.time) + json_stringify(_l);
        if (_key != _s.sent_vs) {
            _s.sent_vs = _key;
            mt_send(MT_TO_ALL, { t: "vs", c: CALENDAR.time, l: _l });
        }
        var _f = mt_story_facts();
        var _fk = json_stringify(_f);
        if (_fk != _s.sent_fa) {
            _s.sent_fa = _fk;
            mt_send(MT_TO_ALL, { t: "sf", f: _f });
        }
        return;
    }
    if (_s.schedules == undefined || _s.schedules.c != CALENDAR.time) { return; }
    for (var _i = 0; _i < NpcId.LEN; _i++) {
        var _want = _s.schedules.l[$ string(_i)];
        var _npc = NPCS[_i];
        if (!is_string(_want) || _npc.is_roommate() || _npc.swap_schedule_request != undefined || T2R.schedule_name(_i) == _want) { continue; }
        // Once per day and schedule: one this game cannot take is left alone.
        var _tk = string(_i) + ":" + string(CALENDAR.time) + ":" + _want;
        if (_s.tried[$ _tk] == true) { continue; }
        _s.tried[$ _tk] = true;
        // The game makes the change once the villager is out of sight.
        _npc.swap_schedule_request = { schedule_name: _want, finish: false };
    }
}

// What a villager does where its schedule leaves it (looks at a shelf, sits down, talks
// at the counter) the game picks at random, for minutes at a time. The host's pick
// counts (`va`): [routine, activity, place, x, y, pose, until]. x is -1 without a spot of
// its own. Only the kinds the town uses: not serving at the inn, nor a spouse's day.
function mt_story_busy_of(_npc) {
    var _h = _npc.activity_handler;
    if (_npc.is_roommate() || _h.routine == undefined || _h.activity == undefined || _h.state == ActivityState.Inactive) { return undefined; }
    if (_h.activity.kind != ActivityKind.TrellisPoint) { return undefined; }
    var _to = _h.target_location;
    var _here = _h.state == ActivityState.Active;
    return [routine_to_string(_h.routine.id), activity_to_string(_h.activity.id), location_id_to_string(_npc.location_position.location_id),
        _to == undefined ? -1 : _to.pos.x, _to == undefined ? -1 : _to.pos.y, _here ? _npc.animation : "", _here ? _h.end_time : -1];
}

function mt_story_busy_tick(_s) {
    if (MIST.is_running() || !mt_night_active() || ARI.end_of_day_status != undefined) { return; }
    if (mt_is_host()) {
        var _new = {};
        var _any = false;
        for (var _i = 0; _i < NpcId.LEN; _i++) {
            var _h = NPCS[_i].activity_handler;
            var _was = _s.busy_sent[$ string(_i)];
            var _now = mt_story_busy_of(NPCS[_i]);
            // Its pose changes when somebody talks to it: only a new pick counts.
            if (_now == undefined || (_was != undefined && _was[1] == _now[1] && _was[3] == _now[3] && _was[4] == _now[4] && _was[6] == _now[6])) { continue; }
            _s.busy_sent[$ string(_i)] = _now;
            _new[$ string(_i)] = _now;
            _any = true;
        }
        if (_any) { mt_send(MT_TO_ALL, { t: "va", c: CALENDAR.time, l: _new }); }
        return;
    }
    for (var _j = 0; _j < NpcId.LEN; _j++) {
        var _npc = NPCS[_j];
        var _a = _npc.activity_handler;
        if (_a == undefined) { continue; }
        if (_a[$ "__mt_pick"] == undefined) {
            _a.__mt_pick = _a.try_get_activity;
            _a.__mt_spot = _a.select_activity_destination;
            _a.__mt_since = undefined;
            _a.try_get_activity = method(_a, function() {
                try {
                    var _w = mt_story_busy_wish(self);
                    if (_w == -1) { return undefined; }
                    if (_w != undefined) { return string_to_activity(_w[1]); }
                } catch (_e) { mmapi_warn_rate_limited("mt_story_pick", MT_MOD, "villager's pick: " + string(_e)); }
                return self.__mt_pick();
            });
            _a.select_activity_destination = method(_a, function(_activity) {
                try {
                    var _w = mt_story_busy_wish(self);
                    if (is_array(_w) && _w[3] >= 0 && string_to_activity(_w[1]) == _activity.id && mt_story_can_reach(self.npc, _w[3], _w[4])) {
                        self.target_location = new LocationPosition(self.npc.location_position.location_id, Vec2(_w[3], _w[4]));
                        return true;
                    }
                } catch (_e) { mmapi_warn_rate_limited("mt_story_spot", MT_MOD, "villager's spot: " + string(_e)); }
                return self.__mt_spot(_activity);
            });
        }
        if (game_paused() || _npc.itinerary != undefined || _a.state != ActivityState.Active || _a.activity == undefined) { continue; }
        var _w = _s.busy[$ string(_j)];
        var _wish = mt_story_busy_wish(_a, false);
        if (!is_array(_wish) || _a.activity.kind != ActivityKind.TrellisPoint) { continue; }
        var _to = _a.target_location;
        var _same = activity_to_string(_a.activity.id) == _wish[1] && (_wish[3] < 0 || (_to != undefined && _to.pos.x == _wish[3] && _to.pos.y == _wish[4]));
        if (!_same) {
            // Once for each word of the host: a spot this game cannot use is left alone.
            if (_w[$ "tried"] == true) { continue; }
            _w.tried = true;
            _a.clear_activity();
        } else if (_wish[6] >= 0 && _w[$ "posed"] != true) {
            _w.posed = true;
            // Until the host's next pick, which comes a moment after its own end.
            _a.end_time = _wish[6] + minutes(20);
            if (_wish[5] != "" && _npc.animation != _wish[5]) { _npc.try_set_animation(_wish[5]); }
        }
    }
}

// Farmhand: what the host's villager does, if it still counts here; -1 while its word
// may be on its way (up to 3 s); undefined when this game picks for itself.
function mt_story_busy_wish(_a, _wait = true) {
    if (!mt_is_guest() || !mt_night_active() || MIST.is_running() || IN_NPC_TIME_JUMP || _a.routine == undefined || _a.npc.is_roommate()) { return undefined; }
    var _s = mt_story_state();
    var _e = _s.busy[$ string(_a.npc.id)];
    if (_e != undefined && _e.c == CALENDAR.time) {
        var _w = _e.w;
        if (_w[0] == routine_to_string(_a.routine.id) && _w[2] == location_id_to_string(_a.npc.location_position.location_id) && (_w[6] < 0 || CLOCK.time < _w[6] + minutes(20))
            && array_contains(_a.routine.activities, string_to_activity(_w[1])) && !array_contains(_a.failure_cache, string_to_activity(_w[1]))) {
            _a.__mt_since = undefined;
            return _w;
        }
    }
    if (!_wait) { return undefined; }
    var _now = __mt_rt().frame;
    if (_a.__mt_since == undefined || _now - _a.__mt_since > 600) { _a.__mt_since = _now; }
    return _now - _a.__mt_since < 180 ? -1 : undefined;
}

// The game stops with an error when a villager is sent where no way leads.
function mt_story_can_reach(_npc, _x, _y) {
    var _at = _npc.location_position;
    if (_at.location_id != CURRENT_LOCATION_ID || (floor(_at.pos.x) == floor(_x) && floor(_at.pos.y) == floor(_y))) { return true; }
    return PATHFINDING.calculate_local_path(_at.pos.x, _at.pos.y, _x, _y, true) != undefined;
}

// --- the seals ---------------------------------------------------------------------
// What was offered at a seal is the farm's (`se`): a guest tells the host what it gave,
// the host adds it up and tells all. The game itself completes a seal only for who
// gives the last thing; when two last things cross, the host does.

// What each seal holds: { seal: { item: count } }.
function mt_story_seals() {
    var _out = {};
    for (var _i = 0; _i < Seal.LEN; _i++) {
        var _have = {};
        var _slots = SEAL_INVENTORIES[_i].slots;
        for (var _k = 0; _k < _slots.count(); _k++) {
            var _l = _slots.get(_k);
            if (_l.item == undefined) { continue; }
            var _id = item_id_to_string(_l.item.item_id);
            _have[$ _id] = (_have[$ _id] ?? 0) + _l.count;
        }
        _out[$ seal_to_string(_i)] = _have;
    }
    return _out;
}

// What a seal asks for: { item: count }.
function mt_story_seal_wants(_name) {
    var _out = {};
    var _quest = QUESTS.get(fiddle_get("seals/" + _name + "/quest"));
    for (var _i = 0; _i < _quest.tasks.count(); _i++) {
        var _req = _quest.tasks.get(_i).requirements[Requirement.SuppliedItems];
        if (!is_array(_req) || array_length(_req) == 0) { continue; }
        for (var _k = 0; _k < ItemId.LEN; _k++) { if (_req[0].items[_k] != 0) { _out[$ item_id_to_string(_k)] = _req[0].items[_k]; } }
    }
    return _out;
}

// The host's word at joining: exactly that lies there.
function mt_story_seals_take(_l) {
    if (!is_struct(_l)) { return; }
    for (var _i = 0; _i < Seal.LEN; _i++) {
        SEAL_INVENTORIES[_i].drain();
        mt_story_seal_fill(_i, _l[$ seal_to_string(_i)]);
    }
    mt_story_state().seals = mt_story_seals();
    // Offered just before the line broke: the host has not confirmed it.
    var _owed = __mt_rt()[$ "seal_owed"];
    if (_owed != undefined) {
        var _names = struct_get_names(_owed);
        for (var _n = 0; _n < array_length(_names); _n++) { mt_send(MT_TO_HOST, { t: "se", s: _names[_n], d: _owed[$ _names[_n]] }); }
    }
}

// Adds what is missing up to `_want` ({ item: count }).
function mt_story_seal_fill(_seal, _want) {
    if (!is_struct(_want)) { return; }
    var _names = struct_get_names(_want);
    for (var _i = 0; _i < array_length(_names); _i++) {
        if (!is_numeric(_want[$ _names[_i]]) || try_string_to_item_id(_names[_i]) == undefined) { continue; }
        var _id = string_to_item_id(_names[_i]);
        var _more = min(999, _want[$ _names[_i]]) - SEAL_INVENTORIES[_seal].item_id_quantity(_id);
        if (_more > 0) { SEAL_INVENTORIES[_seal].add(_id, _more); }
    }
}

function mt_story_seal_tick(_s) {
    var _now = mt_story_seals();
    var _was = _s[$ "seals"];
    _s.seals = _now;
    if (_was == undefined) { return; }
    var _host = mt_is_host();
    for (var _i = 0; _i < Seal.LEN; _i++) {
        var _name = seal_to_string(_i);
        var _gave = {};
        var _ids = struct_get_names(_now[$ _name]);
        for (var _k = 0; _k < array_length(_ids); _k++) {
            var _more = _now[$ _name][$ _ids[_k]] - (_was[$ _name][$ _ids[_k]] ?? 0);
            if (_more > 0) { _gave[$ _ids[_k]] = _more; }
        }
        if (array_length(struct_get_names(_gave)) == 0) { continue; }
        if (_host) { mt_send(MT_TO_ALL, { t: "se", s: _name, l: _now[$ _name] }); continue; }
        var _rt = __mt_rt();
        if (_rt[$ "seal_owed"] == undefined) { _rt.seal_owed = {}; }
        var _o = _rt.seal_owed[$ _name] ?? {};
        var _g = struct_get_names(_gave);
        for (var _q = 0; _q < array_length(_g); _q++) { _o[$ _g[_q]] = (_o[$ _g[_q]] ?? 0) + _gave[$ _g[_q]]; }
        _rt.seal_owed[$ _name] = _o;
        mt_send(MT_TO_HOST, { t: "se", s: _name, d: _gave });
    }
    if (!_host || _s[$ "seal_check"] == undefined || __mt_rt().frame < _s.seal_check.at || MIST.is_running() || array_length(_s.due) > 0) { return; }
    // A guest gave the last thing, three seconds ago, and no scene came of it.
    var _c = _s.seal_check.name;
    _s.seal_check = undefined;
    var _f = fiddle_get("seals/" + _c);
    var _quest = QUEST_LOG.active.get(_f.quest);
    if (_quest == undefined || _quest.current_stage != _f.stage) { return; }
    // It plays for the farmhand who gave it.
    if (_f[$ "cutscene"] != undefined && _s.away[$ _f.cutscene] == true) { return; }
    if (_f[$ "cutscene"] == undefined) {
        _quest.progress();
        drop_item(ItemId.SeedMagicKey, obj_ari.x, obj_ari.y);
    } else if (!MIST.scene_history.contains(_f.cutscene)) {
        _s.seal_scene = _f.cutscene;
        _s.seal_name = _c;
        array_push(_s.due, _f.cutscene);
    }
}

// The other player gave the last thing: an open tablet closes, what is in it comes back.
function mt_story_seal_close() {
    var _menu = ANCHOR.get_menu(Menu.Storage);
    if (_menu == undefined || _menu[$ "left_menu"] == undefined) { return; }
    with (obj_seal_tablet) {
        if (_menu.left_menu.inventory != self.inventory || (self.quest_at_donation_stage() && !self.can_be_completed())) { continue; }
        var _sure = ANCHOR.get_menu(Menu.Popup);
        if (_sure != undefined) { _sure.close(); }
        _menu.close();
        break;
    }
}

function mt_story_seal_heard(_peer, _d) {
    if (!is_string(_d[$ "s"]) || !struct_exists(mt_story_seals(), _d.s)) { return; }
    var _seal = string_to_seal(_d.s);
    var _s = mt_story_state();
    if (!mt_is_host()) {
        if (_peer.id != __mt_rt().host_id || !_s.ready) { return; }
        if (is_struct(_d[$ "l"])) {
            mt_story_seal_tick(_s);     // this player's own of this moment is told first
            mt_story_seal_fill(_seal, _d.l);
            _s.seals = mt_story_seals();
        }
        if (_d[$ "ok"] == 1 && __mt_rt()[$ "seal_owed"] != undefined) { struct_remove(__mt_rt().seal_owed, _d.s); }
        if (is_struct(_d[$ "b"])) {
            // Somebody else had given that already.
            var _back = struct_get_names(_d.b);
            for (var _i = 0; _i < array_length(_back); _i++) { drop_item(array_create(min(99, _d.b[$ _back[_i]]), new LiveItem(string_to_item_id(_back[_i]))), obj_ari.x, obj_ari.y); }
        }
        return;
    }
    if (!is_struct(_d[$ "d"])) { return; }
    mt_story_seal_tick(_s);
    var _want = mt_story_seal_wants(_d.s);
    var _names = struct_get_names(_d.d);
    var _over = {};
    for (var _k = 0; _k < array_length(_names); _k++) {
        var _n = _d.d[$ _names[_k]];
        if (!is_numeric(_n) || _n <= 0 || _want[$ _names[_k]] == undefined) { continue; }
        var _id = string_to_item_id(_names[_k]);
        var _fits = clamp(_want[$ _names[_k]] - SEAL_INVENTORIES[_seal].item_id_quantity(_id), 0, _n);
        if (_fits > 0) { SEAL_INVENTORIES[_seal].add(_id, _fits); }
        if (_n > _fits) { _over[$ _names[_k]] = _n - _fits; }
    }
    _s.seals = mt_story_seals();
    var _all = true;
    var _w = struct_get_names(_want);
    for (var _q = 0; _q < array_length(_w); _q++) { if ((_s.seals[$ _d.s][$ _w[_q]] ?? 0) < _want[$ _w[_q]]) { _all = false; } }
    if (_all) { _s.seal_check = { name: _d.s, at: __mt_rt().frame + 180 }; }
    mt_send(MT_TO_ALL, { t: "se", s: _d.s, l: _s.seals[$ _d.s] });
    var _answer = { t: "se", s: _d.s, ok: 1 };
    if (array_length(struct_get_names(_over)) > 0) { _answer.b = _over; }
    mt_send(_peer.id, _answer);
}

// --- messages ------------------------------------------------------------------------

function mt_story_on_message(_peer, _t, _d) {
    var _s = mt_story_state();
    var _from_host = _peer.id == __mt_rt().host_id;
    if (_t == "st" && is_string(_d[$ "i"]) && array_contains(mt_story_scenes(), _d.i)) {
        if ((!_s.ready || (MIST != undefined && !MIST.scene_history.contains(_d.i))) && _s.running != _d.i && !array_contains(_s.due, _d.i)) {
            if (MIST != undefined && mt_story_beside(_d[$ "w"])) {
                array_push(_s.due, _d.i);
                _s.due_at[$ _d.i] = _d[$ "w"];
            } else { _s.away[$ _d.i] = true; }
        }
    }
    if (_t == "sr" && is_string(_d[$ "i"]) && array_contains(mt_story_scenes(), _d.i)) { array_push(_s.results, { i: _d.i, f: _d[$ "f"] }); }
    if (_t == "qs" && is_string(_d[$ "q"]) && is_numeric(_d[$ "s"])) {
        // Beside the one who did it, or in the scene it came of.
        var _qi = _d[$ "i"];
        var _there = mt_story_beside(_d[$ "w"]) || (is_string(_qi) && (_s.running == _qi || _s.last == _qi || array_contains(_s.due, _qi)));
        array_push(_s.quests, { q: _d.q, s: _d.s, there: _there });
    }
    if (_t == "se") { mt_story_seal_heard(_peer, _d); }
    if (_t == "qa" && _from_host && !_s.ready) { _s.waiting = _d; }
    if (_t == "rb" && _from_host && is_numeric(_d[$ "c"])) { _s.board = { c: _d.c, l: _d[$ "l"] }; }
    if (_t == "sf" && _from_host) {
        if (_s.ready) { mt_story_apply_facts(_d[$ "f"]); }
        else if (_s.waiting != undefined) { _s.waiting.f = _d[$ "f"]; }
    }
    if (_t == "vs" && _from_host && is_struct(_d[$ "l"]) && is_numeric(_d[$ "c"])) { _s.schedules = { c: _d.c, l: _d.l }; }
    if (_t == "va" && _from_host && is_struct(_d[$ "l"]) && is_numeric(_d[$ "c"])) {
        for (var _i = 0; _i < NpcId.LEN; _i++) {
            var _w = _d.l[$ string(_i)];
            if (is_array(_w) && array_length(_w) == 7 && is_string(_w[0]) && is_string(_w[1]) && is_string(_w[2]) && is_string(_w[5])
                && is_numeric(_w[3]) && is_numeric(_w[4]) && is_numeric(_w[6])) { _s.busy[$ string(_i)] = { c: _d.c, w: _w }; }
        }
    }
}
