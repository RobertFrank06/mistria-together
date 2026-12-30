// Mistria Together - MtCouple.gml: players who are a couple, and beds for two.
// SPDX-License-Identifier: GPL-3.0-or-later
//
// Two players can marry (DESIGN section 3), as one marries somebody of the town.
// One stands by the other with a flower or an engagement ring in hand and
// proposes, the other is asked (`cq`), the one who asked picks the day in the
// game's calendar, and on that morning both play the wedding
// (mist_scripts/mt_wedding.mist). A couple can kiss and have two children.
// The host keeps the couples with the farm and tells everyone (`cp`): each is
// { a, b: who ("host" or a farmhand id), an, bn: their names, d: wedding day
// (-1: not picked yet), m: 1 once married, due: the day a child comes (-1),
// k: children { i, n: name, t: skin tone, b: birthday, w: "a", "b" or "cradle" } }.
//
// Going to bed lies the character down in it, for everyone to see, and a bed
// for two has two places. Any two players can share one.
//
// The game's own children need a spouse from the town (it stops with an error
// in the morning otherwise): these are in ARI.children only while the day is
// played, never in the save and never overnight (mt_kids_tick).

#macro obj_mt_mate object("obj_mt_mate")
#macro obj_mt_partner object("obj_mt_partner")
#macro MT_CHILD_DAYS 14

function mt_couple_state() {
    var _rt = __mt_rt();
    if (_rt[$ "couple"] == undefined) { _rt.couple = { list: undefined, asked: undefined, sent: "", kiss: 0 }; }
    return _rt.couple;
}

// Who a player is, for good: "host" or the farmhand id. 0 = this player.
function mt_couple_key(_id) {
    var _rt = __mt_rt();
    if (!_rt.online) { return mt_farm_is_farmhand() ? mt_farm_fhid() : "host"; }     // playing alone
    if (_id == 0 || _id == _rt.self_id) { return mt_is_host() ? "host" : mt_farm_fhid(); }
    if (_id == _rt.host_id) { return "host"; }
    var _p = mt_peer(_id);
    return _p == undefined ? "" : (_p[$ "fhkey"] ?? "");
}

function mt_couple_list() {
    if (!mt_is_host() && (__mt_rt().online || mt_farm_is_farmhand())) { return mt_couple_state().list ?? []; }
    var _f = mt_farm_state();
    if (!is_array(_f[$ "couples"])) { _f.couples = []; }
    return _f.couples;
}

function mt_couple_of(_key) {
    if (_key == "") { return undefined; }
    var _l = mt_couple_list();
    for (var _i = 0; _i < array_length(_l); _i++) { if (_l[_i].a == _key || _l[_i].b == _key) { return _l[_i]; } }
    return undefined;
}

// Engaged or married to somebody of the town.
function mt_couple_in_town() { return ARI.spouse() != undefined || ARI.fiance() != undefined; }

// This player is engaged or married to a player, also while the host plays alone.
function mt_couple_spoken_for() { return ARI != undefined && mt_couple_of(mt_couple_key(0)) != undefined; }

function mt_couple_id(_key) {
    var _rt = __mt_rt();
    if (_key == mt_couple_key(0)) { return _rt.self_id; }
    for (var _i = 0; _i < array_length(_rt.peer_ids); _i++) { if (mt_couple_key(_rt.peer_ids[_i]) == _key) { return _rt.peer_ids[_i]; } }
    return undefined;
}

// --- host ----------------------------------------------------------------------

function mt_couple_engage(_ida, _idb) {
    var _a = mt_couple_key(_ida);
    var _b = mt_couple_key(_idb);
    if (_a == "" || _b == "" || _a == _b || mt_couple_of(_a) != undefined || mt_couple_of(_b) != undefined) { return false; }
    var _me = __mt_rt().self_id;
    array_push(mt_couple_list(), { a: _a, b: _b, an: _ida == _me ? string(ARI.name) : mt_peer_name(_ida), bn: _idb == _me ? string(ARI.name) : mt_peer_name(_idb),
        d: -1, m: 0, due: -1, k: [] });
    mt_couple_tell();
    return true;
}

function mt_couple_part(_id) {
    var _key = mt_couple_key(_id);
    var _l = mt_couple_list();
    for (var _i = array_length(_l) - 1; _i >= 0; _i--) { if (_l[_i].a == _key || _l[_i].b == _key) { array_delete(_l, _i, 1); } }
    mt_couple_tell();
}

function mt_couple_tell(_to = MT_TO_ALL) {
    mt_send(_to, { t: "cp", l: mt_couple_list() });
    if (_to == MT_TO_ALL) { mt_couple_news(mt_couple_list()); }
}

// --- everyone --------------------------------------------------------------------

// What is new in the list: an engagement, a wedding, an end.
function mt_couple_news(_l) {
    var _s = mt_couple_state();
    var _old = _s[$ "known"];
    _s.known = json_parse(json_stringify(_l));
    _s.list = _l;
    if (_old == undefined) { return; }
    var _me = mt_couple_key(0);
    for (var _i = 0; _i < array_length(_l); _i++) {
        var _c = _l[_i];
        var _was = undefined;
        for (var _k = 0; _k < array_length(_old); _k++) { if (_old[_k].a == _c.a && _old[_k].b == _c.b) { _was = _old[_k]; } }
        var _mine = _c.a == _me || _c.b == _me;
        if (_was == undefined) {
            mt_ui_toast(_c.an + " and " + _c.bn + " are engaged!");
            if (_mine) { mt_couple_hearts(); }
            if (_c.a == _me) { mt_couple_give_flower(); mt_couple_pick_day(); }
        } else if (_was.m != 1 && _c.m == 1) {
            if (!_mine) { mt_ui_toast(_c.an + " and " + _c.bn + " are getting married today!"); }
        } else if (_was.d != _c.d && _c.d >= 0) {
            mt_ui_toast("The wedding of " + _c.an + " and " + _c.bn + " is on " + mt_couple_day_name(_c.d));
        }
        if (_was != undefined && array_length(_c.k) > array_length(_was.k)) {
            mt_ui_toast(_c.an + " and " + _c.bn + " have a child: " + _c.k[array_length(_c.k) - 1].n + "!");
            if (_mine) { mt_couple_hearts(); }
        }
    }
    for (var _o = 0; _o < array_length(_old); _o++) {
        if ((_old[_o].a == _me || _old[_o].b == _me) && mt_couple_of(_me) == undefined) { mt_ui_toast("You and " + (_old[_o].a == _me ? _old[_o].bn : _old[_o].an) + " are no longer a couple"); }
    }
}

// The flower or ring that was shown is given away with the yes.
function mt_couple_give_flower() {
    var _held = ARI.held_item();
    if (_held != undefined && _held.item_id == mt_couple_state()[$ "gift"]) { ARI.inventory.slot(ARI.held_item_index).pop(); }
}

function mt_couple_hearts() {
    if (instance_exists(obj_ari)) { obj_ari.bark_emitter.emit(BarkId.Heart, BarkType.Thought, true); }
}

function mt_couple_gift_in_hand() {
    var _h = ARI.held_item();
    return _h != undefined && (_h.item_id == ItemId.EngagementRing || _h.prototype.tags.contains("flower"));
}

function mt_couple_can_ask(_id) {
    return mt_couple_gift_in_hand() && !mt_couple_in_town() && mt_couple_key(_id) != ""
        && mt_couple_of(mt_couple_key(0)) == undefined && mt_couple_of(mt_couple_key(_id)) == undefined;
}

function mt_couple_ask(_id) {
    if (!mt_couple_can_ask(_id)) { return; }
    var _s = mt_couple_state();
    _s.gift = ARI.held_item().item_id;
    _s.asked = _id;
    mt_couple_hearts();
    mt_send(_id, { t: "cq", k: "ask" });
    mt_ui_toast("You asked " + mt_peer_name(_id) + " to marry you");
}

function mt_couple_answer(_id, _yes) {
    if (!_yes) { mt_send(_id, { t: "cq", k: "no" }); return; }
    if (mt_is_host()) { if (!mt_couple_engage(_id, __mt_rt().self_id)) { mt_couple_too_late(); } }
    else { mt_send(MT_TO_HOST, { t: "cq", k: "yes", w: _id }); }
}

// The one who asked has left, or somebody else said yes first.
function mt_couple_too_late() { mt_ui_toast("Too late: one of you is engaged already, or has left"); }

function mt_couple_is_mate(_id) {
    var _c = mt_couple_of(mt_couple_key(0));
    if (_c == undefined) { return false; }
    var _k = mt_couple_key(_id);
    return _k != "" && (_c.a == _k || _c.b == _k);
}

function mt_couple_kiss(_id, _tell) {
    var _p = mt_peer(_id);
    if (_p == undefined || _p.inst == undefined || !instance_exists(_p.inst) || !instance_exists(obj_ari)) { return; }
    if (_tell) { mt_send(_id, { t: "cq", k: "kiss" }); }
    mt_couple_hearts();
    // The one who is kissed may be in the middle of something: then only the heart.
    if (game_paused() || obj_ari.fsm.current_state_id() != PlayerState.Default || obj_ari.is_mounted()) { return; }
    obj_ari.enter_action_animation(_p.inst.x, _p.inst.y);
    obj_ari.fsm.blackboard.set("animation", AnimationName.Kiss);
    mt_couple_state().kiss = __mt_rt().frame;
}

function mt_couple_on_message(_peer, _t, _d) {
    if (_t == "cp") {
        if (_peer.id != __mt_rt().host_id || !is_array(_d[$ "l"])) { return; }
        var _l = [];
        for (var _i = 0; _i < min(200, array_length(_d.l)); _i++) {
            var _c = _d.l[_i];
            if (is_struct(_c) && is_string(_c[$ "a"]) && is_string(_c[$ "b"]) && is_numeric(_c[$ "d"])) {
                array_push(_l, { a: _c.a, b: _c.b, an: string_copy(string(_c[$ "an"]), 1, 32), bn: string_copy(string(_c[$ "bn"]), 1, 32), d: _c.d, m: _c[$ "m"] == 1 ? 1 : 0,
                    due: is_numeric(_c[$ "due"]) ? _c.due : -1, k: mt_kids_read(_c[$ "k"]) });
            }
        }
        mt_couple_news(_l);
        return;
    }
    switch (_d[$ "k"]) {
        case "ask":
            if (!mt_in_world() || mt_couple_in_town() || mt_couple_of(mt_couple_key(0)) != undefined || ANCHOR.get_menu(Menu.Popup) != undefined || MIST.is_running()) {
                mt_send(_peer.id, { t: "cq", k: "no", w: 1 });
                break;
            }
            mt_popup("proposal", mt_peer_name(_peer.id), "Will you marry me?", [["No", mt_couple_answer, [_peer.id, false]], ["Yes!", mt_couple_answer, [_peer.id, true]]]);
            break;
        case "day":
            if (mt_is_host() && is_numeric(_d[$ "d"])) { mt_couple_set_day(mt_couple_key(_peer.id), _d.d); }
            break;
        case "wed":
            if (mt_is_host()) { mt_couple_wed(mt_couple_key(_peer.id), is_numeric(_d[$ "d"]) && abs(_d.d - CALENDAR.time) <= days(1) ? _d.d : CALENDAR.time); }
            break;
        case "look":
            if (is_struct(_d[$ "l"]) && is_array(_d.l[$ "assets"])) {
                mt_couple_state().dress = _d.l;
                mt_couple_state().dress_from = _peer.id;
            }
            break;
        case "child":
            if (!mt_couple_is_mate(_peer.id)) { break; }
            if (!mt_in_world() || ANCHOR.get_menu(Menu.Popup) != undefined || MIST.is_running()) { mt_send(_peer.id, { t: "cq", k: "no", w: 1 }); break; }
            mt_popup("child", mt_peer_name(_peer.id), "Shall we have a child?", [["Not yet", mt_kids_answer, [_peer.id, false]], ["Yes!", mt_kids_answer, [_peer.id, true]]]);
            break;
        case "childyes":
            if (mt_is_host()) { mt_kids_expect(mt_couple_key(_peer.id)); }
            break;
        case "born":
            if (_peer.id == __mt_rt().host_id) { mt_kids_name(); }
            break;
        case "kid":
            if (mt_is_host()) { mt_kids_add(mt_couple_key(_peer.id), _d[$ "c"]); }
            break;
        case "where":
            if (mt_is_host()) { mt_kids_where(mt_couple_key(_peer.id), _d[$ "i"], _d[$ "w"]); }
            break;
        case "yes":
            // Only the host is told; `w` = who asked.
            if (mt_is_host() && is_numeric(_d[$ "w"]) && !mt_couple_engage(_d.w, _peer.id)) { mt_send(_peer.id, { t: "cq", k: "no", w: 2 }); }
            break;
        case "no":
            if (_d[$ "w"] == 2) { mt_couple_too_late(); break; }
            if (mt_couple_state().asked == _peer.id || mt_couple_is_mate(_peer.id)) { mt_ui_toast(mt_peer_name(_peer.id) + (_d[$ "w"] == 1 ? " cannot answer right now" : " said no")); }
            mt_couple_state().asked = undefined;
            break;
        case "kiss":
            if (mt_couple_is_mate(_peer.id)) { mt_couple_kiss(_peer.id, false); }
            break;
        case "end":
            if (mt_is_host()) { mt_couple_part(_peer.id); }
            break;
    }
}

// The panel's line: undefined without a partner.
function mt_couple_line() {
    var _c = mt_couple_of(mt_couple_key(0));
    if (_c == undefined) { return undefined; }
    var _name = _c.a == mt_couple_key(0) ? _c.bn : _c.an;
    if (_c.m == 1) { return "Married to " + _name; }
    return "Engaged to " + _name + (_c.d < 0 ? "" : ", wedding on " + mt_couple_day_name(_c.d));
}

function mt_couple_open() {
    var _line = mt_couple_line();
    if (_line == undefined) { return; }
    var _c = mt_couple_of(mt_couple_key(0));
    var _b = [["Close"], ["End it", mt_couple_end_ask]];
    if (_c.m != 1 && _c.a == mt_couple_key(0)) { array_push(_b, ["Pick the day", mt_couple_pick_day]); }
    if (_c.m == 1 && _c.due < 0 && array_length(_c.k) < 2) { array_push(_b, ["Have a child", mt_kids_ask]); }
    if (_c.due >= 0) { _line += ". A child is on the way!"; }
    mt_popup("couple", "The two of you", _line, _b);
}

// It cannot be taken back, and their children go with it.
function mt_couple_end_ask(_unused = 0) {
    var _c = mt_couple_of(mt_couple_key(0));
    if (_c == undefined) { return; }
    var _name = _c.a == mt_couple_key(0) ? _c.bn : _c.an;
    mt_popup("couple_end", "End it?", "You and " + _name + " are no longer a couple then." + (array_length(_c.k) > 0 ? " Your children leave the farm for good." : ""),
        [["No"], ["Yes, end it", mt_couple_end]]);
}

function mt_couple_end(_unused = 0) {
    if (mt_is_host()) { mt_couple_part(__mt_rt().self_id); } else { mt_send(MT_TO_HOST, { t: "cq", k: "end" }); }
}

// --- each frame ----------------------------------------------------------------------

function mt_couple_tick() {
    var _rt = __mt_rt();
    if (!_rt.online || !mt_in_world()) { return; }
    var _s = mt_couple_state();
    // The kiss is over (its animation has no end of its own).
    if (_s.kiss > 0 && _rt.frame - _s.kiss > 70) {
        _s.kiss = 0;
        if (obj_ari.fsm.current_state_id() == PlayerState.AnimateAndThen) { obj_ari.fsm.change_state(PlayerState.Default); }
    }
    for (var _i = 0; _i < array_length(_rt.peer_ids); _i++) { mt_couple_touch(_rt.peers[$ string(_rt.peer_ids[_i])]); }
    if (mt_is_host() && _rt.frame % 60 == 33) {
        if (_s.list == undefined) { mt_couple_news(mt_couple_list()); }
        mt_couple_host_days();
    }
}

// What the player can press on another player's character.
function mt_couple_touch(_peer) {
    if (_peer == undefined || _peer.inst == undefined || !instance_exists(_peer.inst)) { return; }
    var _g = _peer.inst;
    var _t = _g[$ "mt_mate"];
    if (_t == undefined || !instance_exists(_t)) {
        _t = instance_create_depth(_g.x, _g.y, 0, obj_mt_mate);
        _t.mt_id = _peer.id;
        _g.mt_mate = _t;
    }
    _t.x = _g.x;
    _t.y = _g.y;
    _t.mt_still = _g.mt_anim == AnimationName.Idle;
    mt_kids_on_back(_peer);
}

function mt_couple_untouch(_g) {
    var _t = _g[$ "mt_mate"];
    if (_t != undefined && instance_exists(_t)) { instance_destroy(_t); }
    _g.mt_mate = undefined;
}

object_create(
    "obj_mt_mate",
    object_reserve("par_interactable"),
    {
        sprite_index: undefined,
        create: function() {
            event_inherit(ObjectEvent.Create);
            self.mask_index = spr_npc_shadow;
            self.interactable_mode = InteractableMode.Circle;
            self.mt_id = -1;
            self.mt_still = false;
            self.register_interaction(InputId.Throw, mt_menu_text("Propose"), function() { mt_couple_ask(self.mt_id); }, function() {
                return self.mt_still && SCREEN_FADER.is_in() && !obj_ari.is_mounted() && mt_couple_can_ask(self.mt_id);
            });
            self.register_interaction(InputId.SecondaryInteract, mt_menu_text("Kiss"), function() { mt_couple_kiss(self.mt_id, true); }, function() {
                return self.mt_still && SCREEN_FADER.is_in() && obj_ari.fsm.current_state_id() == PlayerState.Default && ARI.held_animal_id == undefined && mt_couple_is_mate(self.mt_id);
            });
        },
        draw: function(draw_x, draw_y, alpha) {},
    }
);

// --- the wedding -------------------------------------------------------------------

function mt_couple_day_name(_day) {
    static _seasons = ["spring", "summer", "fall", "winter"];
    return "day " + string(get_days(_day) + 1) + " of " + _seasons[get_seasons(_day)];
}

// The game's own wedding calendar, for the one who asked. The first free day
// counts until another is picked.
function mt_couple_pick_day(_unused = 0) {
    var _c = mt_couple_of(mt_couple_key(0));
    if (_c == undefined || _c.m == 1) { return; }
    ARI.proposal_date = CALENDAR.time;
    var _first = CALENDAR.time;
    for (var _i = 0; _i < 20 && !date_eligible_for_wedding(_first); _i++) { _first += days(1); }
    if (_c.d < 0) { mt_couple_say_day(_first); }
    spawn_calendar_ui(_first)
        .with_filter(date_eligible_for_wedding)
        .with_today(CALENDAR.time)
        .with_banner("misc_local/select_your_wedding_day")
        .enable_selection(function(_ui) {
            var _p = mt_menu_escape(popup_creator("misc_local/confirmation", ANCHOR.wrap_for_local(format(local_get("misc_local/wedding_date_confirmation"), localize_date(_ui.time, false)))));
            _p.create_button("misc_local/no");
            _p.create_button("misc_local/yes", function(_u) { mt_couple_say_day(_u.time); _u.close(); }, [_ui]);
            _p.spawn();
        })
        .build();
}

function mt_couple_say_day(_day) {
    if (mt_is_host()) { mt_couple_set_day(mt_couple_key(0), _day); } else { mt_send(MT_TO_HOST, { t: "cq", k: "day", d: _day }); }
}

function mt_couple_set_day(_key, _day) {
    var _c = mt_couple_of(_key);
    _day = days(floor(_day / days(1)));
    if (_c == undefined || _c.m == 1 || _day <= CALENDAR.time || _day > CALENDAR.time + days(20)) { return; }
    _c.d = _day;
    mt_couple_tell();
}

// `_day`: of the game that plays it. The host may still be at the summary, the day before.
function mt_couple_wed(_key, _day = CALENDAR.time) {
    var _c = mt_couple_of(_key);
    if (_c == undefined || _c.m == 1) { return; }
    _c.m = 1;
    _c.d = _day;        // the anniversary
    mt_couple_tell();
}

// Host, once a second: a wedding that could not be today (one of them is not
// here) is tomorrow; a child that is due is announced to the one who names it.
function mt_couple_host_days() {
    var _s = mt_couple_state();
    if (_s[$ "day"] != CALENDAR.time) { _s.day = CALENDAR.time; _s.day_seconds = 0; _s.wed_from = 0; }
    if (MIST.is_running() || ANCHOR.get_menu(Menu.Eod) != undefined) { return; }
    _s.day_seconds += 1;
    var _l = mt_couple_list();
    for (var _i = 0; _i < array_length(_l); _i++) {
        var _c = _l[_i];
        // They may take their time at the summary.
        if (_c.m != 1 && _c.d >= 0 && _c.d <= CALENDAR.time && (mt_couple_at_summary(_c.a) || mt_couple_at_summary(_c.b))) { _s.wed_from = _s.day_seconds; }
        if (_c.m != 1 && _c.d >= 0 && _c.d <= CALENDAR.time && _s.day_seconds - _s.wed_from > 45) { _c.d = CALENDAR.time + days(1); mt_couple_tell(); }
        if (_c.due >= 0 && _c.due <= CALENDAR.time && _s.day_seconds % 15 == 5) {
            var _who = mt_couple_id(_c.a);
            if (_who == undefined || mt_couple_id(_c.b) == undefined) { continue; }
            if (_who == __mt_rt().self_id) { mt_kids_name(); } else { mt_send(_who, { t: "cq", k: "born" }); }
        }
    }
}

function mt_couple_at_summary(_key) {
    var _p = mt_peer(mt_couple_id(_key) ?? -1);
    return _p != undefined && _p[$ "loc"] == "";
}

// The wedding day in the game's calendar, summary and weather. Not in the save:
// without the mod the game would marry this player to Juniper that morning.
function mt_couple_date_tick() {
    var _rt = __mt_rt();
    var _c = mt_couple_of(mt_couple_key(0));
    if (_c != undefined && _c.d >= 0) { ARI.wedding_date = _c.d; _rt.wed_ours = true; }
    else if (_rt[$ "wed_ours"] == true) { ARI.wedding_date = undefined; _rt.wed_ours = false; }
    return _c;
}

// The game asks for its own wedding on that morning (wake_up_sequence): a
// player's wedding is another scene, and only with the other one here.
function mt_couple_wrap_scenes() {
    if (MIST == undefined || MIST[$ "__mt_request"] != undefined) { return; }
    MIST.__mt_request = MIST.request_scene;
    MIST.request_scene = method(MIST, mt_couple_request_scene);
}

function mt_couple_request_scene(_scene) {
    if (_scene == "wedding" && __mt_rt()[$ "wed_ours"] == true) {
        var _c = __mt_rt().online ? mt_couple_of(mt_couple_key(0)) : undefined;
        var _id = _c == undefined ? undefined : mt_couple_id(_c.a == mt_couple_key(0) ? _c.b : _c.a);
        var _s = mt_couple_state();
        // Once, on the morning itself. Not asked of `m`: the other game may have
        // begun a moment ago, and then the two are married already.
        if (_id == undefined || _s[$ "morning"] != CALENDAR.time || _s[$ "wed_day"] == CALENDAR.time) { return false; }
        _s.wed_day = CALENDAR.time;
        _s.partner = _id;
        _s.dressed = 0;
        // The other one may have been quicker: their clothes are here already.
        if (_s[$ "dress_from"] != _id) { _s.dress = undefined; }
        __mt_rt().wed_name = mt_peer_name(_id);
        mt_log("the wedding with player " + string(_id));
        _scene = "mt_wedding";
    }
    return MIST.__mt_request(_scene);
}

// Also without a connection, and after one that was lost, when nothing is known of the
// other one any more: the scene waits for `mt_both_dressed` and would never end.
function mt_couple_scene_tick() {
    var _s = mt_couple_state();
    var _online = __mt_rt().online;
    if (!MIST.is_running() || MIST.active_cutscene == undefined || MIST.active_cutscene.id != "mt_wedding") {
        if (_s[$ "wedding"] != undefined) { _s.wedding = undefined; _s.dress = undefined; }
        return;
    }
    if (_s[$ "dressed"] == undefined) { _s.dressed = 0; }
    if (_s[$ "wedding"] == undefined && _online) {
        _s.wedding = 1;
        if (mt_is_host()) { mt_couple_wed(mt_couple_key(0)); } else { mt_send(MT_TO_HOST, { t: "cq", k: "wed", d: CALENDAR.time }); }
    }
    var _peer = _online ? mt_peer(_s[$ "partner"] ?? -1) : undefined;
    if (_s.dressed == 0 && MIST.blackboard.get("mt_dressed") == true) {
        _s.dressed = 1;
        var _outfit = MIST.blackboard.get("wedding_outfit") ?? MIST.runtime.blackboard.get("wedding_outfit");
        if (_peer != undefined) { mt_send(_s.partner, { t: "cq", k: "look", l: (_outfit ?? ARI.animation_assets()).serialize() }); }
    } else if (_s.dressed > 0) {
        _s.dressed += 1;
        // Two minutes for the other one to choose; not at all if they left.
        if (_s.dressed < 1000000 && (_s[$ "dress"] != undefined || _peer == undefined || _s.dressed > 7200)) {
            _s.dressed = 1000000;
            MIST.blackboard.set("mt_both_dressed", true);
        }
    }
    // The other one: the game's second player figure, with their looks.
    var _v = instance_exists(obj_void_ari) ? instance_find(obj_void_ari, 0) : undefined;
    if (_v != undefined && _v[$ "mt_look_key"] == undefined) {
        _v.par = new PlayerAnimationRuntime();
        _v.par.cardinal = Cardinal.North;
        _v.par.set_animation(AnimationName.Idle);
        _v.mt_assets = [];
        _v.mt_look_key = "";
        var _look = _s[$ "dress"] ?? (_peer == undefined ? _s[$ "last_look"] : _peer[$ "look"]);
        _s.last_look = _look;
        if (_look != undefined) { mt_ghost_apply_look(_v, { look: _look, look_key: "wedding", name: "the other player" }); }
        _v.visible = false;     // its own drawing has stars all over it
        instance_create_depth(_v.x, _v.y, _v.depth, obj_mt_partner);
    }
}

// What Elsie says names the other player.
function mt_couple_filter_line(_value, _ctx) {
    if (!is_string(_value) || string_pos("PARTNER", _value) == 0 || MIST.active_cutscene == undefined || MIST.active_cutscene.id != "mt_wedding") { return undefined; }
    return string_replace_all(_value, "PARTNER", mt_menu_text(__mt_rt()[$ "wed_name"] ?? "your partner"));
}

object_create(
    "obj_mt_partner",
    undefined,
    {
        sprite_index: undefined,
        create: function() {},
        step: function() {
            if (!instance_exists(obj_void_ari)) { instance_destroy(); return; }
            self.x = obj_void_ari.x;
            self.y = obj_void_ari.y;
            self.depth = obj_void_ari.depth;
        },
        draw: function(draw_x, draw_y, alpha) {
            if (instance_exists(obj_void_ari) && instance_exists(obj_ari)) { obj_void_ari.par.draw(draw_x + obj_ari.par_offset.x, draw_y + obj_ari.par_offset.y); }
        },
    }
);

// --- children ----------------------------------------------------------------------

function mt_kids_read(_k) {
    var _out = [];
    if (!is_array(_k)) { return _out; }
    for (var _i = 0; _i < min(2, array_length(_k)); _i++) {
        var _c = _k[_i];
        if (!is_struct(_c) || !is_numeric(_c[$ "i"]) || _c.i < 0 || _c.i >= ChildId.LEN || !is_numeric(_c[$ "b"])) { continue; }
        array_push(_out, { i: floor(_c.i), n: string_copy(string(_c[$ "n"]), 1, 20), t: _c[$ "t"] == ChildSkinTone.Darker ? ChildSkinTone.Darker : ChildSkinTone.Lighter,
            b: _c.b, w: (_c[$ "w"] == "a" || _c[$ "w"] == "b") ? _c.w : "cradle" });
    }
    return _out;
}

function mt_kids_ask(_unused = 0) {
    var _c = mt_couple_of(mt_couple_key(0));
    var _id = _c == undefined ? undefined : mt_couple_id(_c.a == mt_couple_key(0) ? _c.b : _c.a);
    if (_id == undefined) { mt_ui_toast("The two of you have to be here for that"); return; }
    mt_send(_id, { t: "cq", k: "child" });
}

function mt_kids_answer(_id, _yes) {
    if (!_yes) { mt_send(_id, { t: "cq", k: "no" }); return; }
    if (mt_is_host()) { mt_kids_expect(mt_couple_key(0)); } else { mt_send(MT_TO_HOST, { t: "cq", k: "childyes" }); }
}

function mt_kids_expect(_key) {
    var _c = mt_couple_of(_key);
    if (_c == undefined || _c.m != 1 || _c.due >= 0 || array_length(_c.k) >= 2) { return; }
    _c.due = CALENDAR.time + days(MT_CHILD_DAYS);
    mt_couple_tell();
}

// The child is here: the one who proposed gives it a name, in the game's own popup.
function mt_kids_name() {
    var _c = mt_couple_of(mt_couple_key(0));
    if (_c == undefined || _c.due < 0 || _c.due > CALENDAR.time || !mt_in_world() || game_paused() || MIST.is_running() || ANCHOR.get_menu(Menu.Popup) != undefined) { return; }
    var _id = irandom(ChildId.LEN - 1);
    if (array_length(_c.k) > 0 && _c.k[0].i == _id) { _id = (_id + 1) % ChildId.LEN; }
    var _child = new Child(_id, CALENDAR.time, ARI.animation_assets().skin_tone >= CHILDREN[_id].tone_threshold ? ChildSkinTone.Darker : ChildSkinTone.Lighter);
    var _p = create_child_naming_popup(_child);
    __mt_rt().naming = { child: _child, popup: _p };
    mt_couple_hearts();
}

// The naming popup says it is done on the scene blackboard.
function mt_kids_naming_tick() {
    var _rt = __mt_rt();
    var _n = _rt[$ "naming"];
    if (_n == undefined) { return; }
    if (MIST.blackboard.try_take("naming_done", false) == true) {
        _rt.naming = undefined;
        var _kid = { i: _n.child.id, n: _n.child.name, t: _n.child.skin_tone, b: CALENDAR.time, w: "a" };
        if (mt_is_host()) { mt_kids_add(mt_couple_key(0), _kid); } else { mt_send(MT_TO_HOST, { t: "cq", k: "kid", c: _kid }); }
        ARI.give_item(string_to_item_id("baby_cradle"));
    } else if (ANCHOR.get_menu(Menu.Popup) == undefined) { _rt.naming = undefined; }     // asked again
}

function mt_kids_add(_key, _kid) {
    var _c = mt_couple_of(_key);
    var _k = mt_kids_read([_kid]);
    if (_c == undefined || array_length(_k) == 0 || _c.due < 0 || _c.due > CALENDAR.time || array_length(_c.k) >= 2) { return; }
    _c.due = -1;
    array_push(_c.k, _k[0]);
    mt_couple_tell();
}

// `w`: "me" (the one who says so carries it) or "cradle".
function mt_kids_where(_key, _id, _w) {
    var _c = mt_couple_of(_key);
    if (_c == undefined) { return; }
    for (var _i = 0; _i < array_length(_c.k); _i++) {
        if (_c.k[_i].i == _id) { _c.k[_i].w = _w == "me" ? (_c.a == _key ? "a" : "b") : "cradle"; }
    }
    mt_couple_tell();
}

// Once a second, where the farm is: a child whose parent left with it is in the
// cradle again. Not at once, for a connection that comes back.
function mt_kids_of_absent() {
    if (mt_is_guest() || (!mt_is_host() && mt_farm_is_farmhand())) { return; }
    var _s = mt_couple_state();
    if (_s[$ "kid_gone"] == undefined) { _s.kid_gone = {}; }
    var _l = mt_couple_list();
    for (var _i = 0; _i < array_length(_l); _i++) {
        for (var _j = 0; _j < array_length(_l[_i].k); _j++) {
            var _kid = _l[_i].k[_j];
            if (_kid.w == "cradle") { continue; }
            var _key = _kid.w == "a" ? _l[_i].a : _l[_i].b;
            if (mt_couple_id(_key) != undefined) { struct_remove(_s.kid_gone, _key); continue; }
            _s.kid_gone[$ _key] = (_s.kid_gone[$ _key] ?? 0) + 1;
            if (_s.kid_gone[$ _key] < 20) { continue; }
            _kid.w = "cradle";
            if (mt_is_host()) { mt_couple_tell(); }
        }
    }
}

// In place of Child.set_location, which asks for a spouse from the town.
function mt_kid_set_location(_where) {
    self.location = _where;
    build_obj_ari_par_from(ARI.animation_assets());
    var _w = _where == ChildLocation.WithAri ? "me" : "cradle";
    var _rt = __mt_rt();
    var _c = mt_couple_of(mt_couple_key(0));
    // Shown at once, not only when the host has answered.
    for (var _i = 0; _c != undefined && _i < array_length(_c.k); _i++) {
        if (_c.k[_i].i == self.id) { _c.k[_i].w = _w == "me" ? (_c.a == mt_couple_key(0) ? "a" : "b") : "cradle"; }
    }
    if (mt_is_host()) { mt_couple_tell(); }
    else if (_rt.online) { mt_send(MT_TO_HOST, { t: "cq", k: "where", i: self.id, w: _w }); }
}

function mt_kids_strip() {
    var _any = false;
    for (var _i = array_length(ARI.children) - 1; _i >= 0; _i--) {
        if (ARI.children[_i][$ "mt"] == true) { array_delete(ARI.children, _i, 1); _any = true; }
    }
    return _any;
}

// Before a save, whatever comes of it: ours are not in it.
function mt_couple_before_save() {
    mt_kids_strip();
    if (__mt_rt()[$ "wed_ours"] == true) { ARI.wedding_date = undefined; }
}

function mt_kids_tick(_c) {
    if (!mt_in_world() || ANCHOR.get_menu(Menu.Eod) != undefined || ARI.end_of_day_status != undefined || MIST.is_running()) { mt_kids_strip(); return; }
    mt_kids_naming_tick();
    var _me = mt_couple_key(0);
    var _mine = _c == undefined ? "" : (_c.a == _me ? "a" : "b");
    var _changed = false;
    // Gone, carried by the other one, or in another place than here.
    for (var _i = array_length(ARI.children) - 1; _i >= 0; _i--) {
        var _k = ARI.children[_i];
        if (_k[$ "mt"] != true) { continue; }
        var _want = undefined;
        for (var _j = 0; _c != undefined && _j < array_length(_c.k); _j++) { if (_c.k[_j].i == _k.id) { _want = _c.k[_j]; } }
        if (_want == undefined || (_want.w != "cradle" && _want.w != _mine)) { array_delete(ARI.children, _i, 1); _changed = true; continue; }
        var _loc = _want.w == "cradle" ? ChildLocation.InCradle : ChildLocation.WithAri;
        if (_k.location != _loc) { _k.location = _loc; _changed = true; }
    }
    for (var _j = 0; _c != undefined && _j < array_length(_c.k); _j++) {
        var _w = _c.k[_j];
        if (_w.w != "cradle" && _w.w != _mine) { continue; }
        // No cradle in the house: one of them has it.
        if (_w.w == "cradle" && __mt_rt().frame % 60 != 7) { continue; }
        var _have = false;
        for (var _i = 0; _i < array_length(ARI.children); _i++) { if (ARI.children[_i].id == _w.i) { _have = true; } }
        if (_have) { continue; }
        var _nocradle = _w.w == "cradle" && find_cradle() == undefined;
        if (_nocradle && _mine != "a" && mt_couple_id(_c.a) != undefined) { continue; }
        var _child = new Child(_w.i, _w.b, _w.t);
        _child.name = _w.n;
        _child.mt = true;
        _child.set_location = method(_child, mt_kid_set_location);
        _child.location = _w.w == "cradle" && !_nocradle ? ChildLocation.InCradle : ChildLocation.WithAri;
        array_push(ARI.children, _child);
        if (_nocradle) { _child.set_location(ChildLocation.WithAri); }
        _changed = true;
    }
    if (_changed) {
        build_obj_ari_par_from(ARI.animation_assets());
        mt_kids_show_cradle();
    }
}

// The cradle of this room shows who sleeps in it.
function mt_kids_show_cradle() {
    var _at = find_cradle();
    if (_at == undefined || GRIDS[_at.location_id] != GRID) { return; }
    var _r = GRID.node_parent[_at.ni].renderer;
    if (_r == undefined || !instance_exists(_r) || _r[$ "baby_renderable"] == undefined) { return; }
    _r.baby_renderable.animation = undefined;
    for (var _i = 0; _i < array_length(ARI.children); _i++) {
        if (ARI.children[_i].location != ChildLocation.InCradle) { continue; }
        _r.baby_renderable.animation = ARI.children[_i].get_sprite("sleep_south");
        _r.baby_renderable.y = _r.y + 8;
        _r.baby_renderable.depth = _r.depth - 1;
    }
}

// The child another player carries, on their back.
function mt_kids_on_back(_peer) {
    var _g = _peer.inst;
    var _key = mt_couple_key(_peer.id);
    var _c = mt_couple_of(_key);
    var _want = "";
    for (var _i = 0; _c != undefined && _i < array_length(_c.k); _i++) {
        if (_c.k[_i].w == (_c.a == _key ? "a" : "b")) { _want = format("baby_back_{ChildId}_{ChildSkinTone}", _c.k[_i].i, _c.k[_i].t); }
    }
    if ((_g[$ "mt_baby"] ?? "") == _want && _g[$ "mt_baby_look"] == _g.mt_look_key) { return; }
    if ((_g[$ "mt_baby"] ?? "") != "") { _g.par.remove_asset(_g.mt_baby); }
    if (_want != "") { _g.par.set_asset(_want, 1); }
    else if ((_g[$ "mt_baby"] ?? "") != "") { _g.mt_look_key = ""; mt_ghost_apply_look(_g, _peer); }
    _g.mt_baby = _want;
    _g.mt_baby_look = _g.mt_look_key;
}

// Every frame, also while playing alone.
function mt_couple_always_tick() {
    if (ARI == undefined || !__mt_rt().ever_in_world) { return; }
    mt_couple_wrap_scenes();
    mt_couple_scene_tick();
    if (__mt_rt().frame % 60 == 21) { mt_kids_of_absent(); }
    mt_kids_tick(mt_couple_date_tick());
}

// --- beds --------------------------------------------------------------------------------

// Where this player lies in a bed: { x, y, side }. A bed for two has a left and
// a right place. The one the other player lies in is taken.
function mt_bed_place(_node) {
    var _half = ceil((ds_grid_width(_node.prototype.collision_grid) * 8) / 2);
    var _x = _node.top_left_x * 8 + _half;
    var _y = _node.top_left_y * 8 + bed_sleep_offset(_node.object_id).y;
    var _off = _node.prototype.bed_kind == BedKind.Double ? 10 : 6;
    var _rt = __mt_rt();
    // A spouse from the town has the right place.
    var _side = (ARI.has_spouse() || _rt.self_id % 2 == 1) ? -1 : 1;
    if (!ARI.has_spouse()) {
        for (var _i = 0; _i < array_length(_rt.peer_ids); _i++) {
            var _p = _rt.peers[$ string(_rt.peer_ids[_i])];
            if (_p == undefined || _p.inst == undefined || !instance_exists(_p.inst)) { continue; }
            if (abs(_p.inst.y - _y) < 6 && abs(_p.inst.x - (_x + _side * _off)) < 5) { _side = -_side; break; }
        }
    }
    return { x: _x + _side * _off, y: _y, side: _side };
}

function mt_bed_lie_down(_node) {
    var _rt = __mt_rt();
    if (_node == undefined || !instance_exists(obj_ari) || obj_ari.is_mounted()) { return; }
    var _at = mt_bed_place(_node);
    _rt.lying = { x: obj_ari.x, y: obj_ari.y, room: CURRENT_LOCATION_ID, side: _at.side, mate: false };
    obj_ari.fsm.change_state(PlayerState.Dummy);
    obj_ari.par.unset_all_modifiers();
    obj_ari.par.remove_held_sprite();
    obj_ari.x = _at.x;
    obj_ari.y = _at.y;
    obj_ari.cardinal = Cardinal.South;
    obj_ari.par.set_cardinal(Cardinal.South);
    obj_ari.set_animation(AnimationName.SleepLoop);
    update_depth_items(obj_ari);
}

function mt_bed_stand_up() {
    var _rt = __mt_rt();
    var _l = _rt[$ "lying"];
    _rt.lying = undefined;
    if (_l == undefined || !instance_exists(obj_ari)) { return; }
    if (CURRENT_LOCATION_ID == _l.room) {
        var _spot = mt_sync_free_spot(GRID, _l.x, _l.y);
        obj_ari.x = _spot.x;
        obj_ari.y = _spot.y;
    }
    obj_ari.set_animation(AnimationName.Idle);
    if (obj_ari.fsm.current_state_id() == PlayerState.Dummy) { obj_ari.fsm.change_state(PlayerState.Default); }
    update_depth_items(obj_ari);
}

function mt_bed_tick() {
    var _rt = __mt_rt();
    var _n = mt_night_state();
    // The morning: beside each other again, not both in the middle of the bed.
    if (_rt[$ "woke_side"] != undefined && mt_in_world() && !MIST.is_running() && ANCHOR.get_menu(Menu.Eod) == undefined) {
        var _a = obj_ari.par.base_animation();
        if (_a == AnimationName.SleepLoop && !ARI.has_spouse()) {
            var _bed = player_bed();
            if (_bed != undefined) {
                obj_ari.x += _rt.woke_side * (GRIDS[_bed.location_id].node_parent[_bed.ni].prototype.bed_kind == BedKind.Double ? 10 : 6);
            }
            _rt.woke_side = undefined;
        } else if (obj_ari.fsm.current_state_id() == PlayerState.Default) { _rt.woke_side = undefined; }
    }
    var _l = _rt[$ "lying"];
    if (_l == undefined) { return; }
    if (!mt_in_world()) { return; }
    // The game may stand the player up when the scene of falling asleep begins.
    if (MIST.is_running() && MIST.active_cutscene.id == "mt_sleep" && obj_ari.par.base_animation() != AnimationName.SleepLoop) {
        obj_ari.set_animation(AnimationName.SleepLoop);
    }
    // Up again, unless the night is what ended the waiting.
    if (!_n.bed && !_n.gate_open && !_n.held && !MIST.is_running() && ARI.end_of_day_status == undefined) { mt_bed_stand_up(); return; }
    // The two of a couple in one bed.
    if (_n.bed && !_l.mate) {
        for (var _i = 0; _i < array_length(_rt.peer_ids); _i++) {
            var _p = _rt.peers[$ string(_rt.peer_ids[_i])];
            if (_p == undefined || _p.inst == undefined || !instance_exists(_p.inst) || !mt_couple_is_mate(_p.id)) { continue; }
            if (_p.inst.mt_anim == AnimationName.SleepLoop && abs(_p.inst.y - obj_ari.y) < 6 && abs(_p.inst.x - obj_ari.x) < 28) { _l.mate = true; mt_couple_hearts(); }
        }
    }
}

// The night is over (called on the new day): remember the side for waking up.
function mt_bed_on_new_day() {
    var _rt = __mt_rt();
    mt_couple_state().morning = CALENDAR.time;
    if (_rt[$ "lying"] != undefined) { _rt.woke_side = _rt.lying.side; }
    _rt.lying = undefined;
}
