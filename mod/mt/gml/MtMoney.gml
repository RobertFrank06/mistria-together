// Mistria Together - MtMoney.gml: wallets and the shipping bin.
// SPDX-License-Identifier: GPL-3.0-or-later
//
// Every game would pay out the whole shipping bin at its own overnight summary.
// Instead the host totals the bin when the night starts, each game cancels its
// local payout (player.gold_delta filter) and pays its share once the new morning
// is in place. Shared wallet (default): all of it goes into the one pot. Separate
// wallets: whoever put an item in is paid for it, also who is not there that night
// (mt_money_bin_changed); everything else a player earns or spends is their own.
//
// The ledger (DESIGN.md section 6, as in Stardew Valley): the host's save is
// the only record of gold. Its tag holds the wallet mode and one balance per
// farmhand, keyed by the farmhand's permanent id (`fhid`). A farmhand's own
// gold is overwritten by the host's value when it joins (`gm`), and its
// changes are reported back (`gr`). Leaving never moves gold.

function mt_money_state() {
    var _rt = __mt_rt();
    if (_rt[$ "money"] == undefined) {
        _rt.money = {
            plan: undefined,        // { day, bin, share } from the host's `ng`
            cancelled: false,       // the local bin payout was held back this night
            local_bin: 0,           // what the local game would have paid
            paying: false,
            paid_day: -1,
            last_share: 0,
            // wallet mode (host decides): "separate" or "shared"
            mode: "separate",
            pending: "",            // host: mode to apply at the next morning
            balance_sent: -1,       // host: last shared balance broadcast
            ledger: {},             // host: { <fhid>: { gold, name } } for every farmhand of the farm
            peer_fhid: {},          // host: player number (this session) -> fhid, from `hi`
            peer_run: {},           // host: player number -> the game process behind it
            peer_late: {},          // host: came back during the summary, paid in the host's morning
            gold_reported: -1,      // guest: last gold reported to the host
            synced: false,          // guest: the host's `gm` arrived this session
            seq: 0,
        };
    }
    return _rt.money;
}

// --- pure logic --------------------------------------------------------------------

// Even split of `_total` between `_ids`; the remainder goes to `_host_id`.
function mt_money_split(_total, _ids, _host_id) {
    var _shares = {};
    var _n = array_length(_ids);
    if (_n == 0) { return _shares; }
    var _base = floor(_total / _n);
    var _rest = _total - _base * _n;
    for (var _i = 0; _i < _n; _i++) {
        _shares[$ string(_ids[_i])] = _base + (_ids[_i] == _host_id ? _rest : 0);
    }
    return _shares;
}

// --- the bin ---------------------------------------------------------------------------

// What the shipping bins would pay right now (the game's own valuation).
function mt_money_bin_total() {
    var _total = 0;
    var _bins = shipping_bins();
    for (var _b = 0; _b < _bins.count(); _b++) {
        var _slots = _bins.get(_b).inventory.slots;
        for (var _s = 0; _s < _slots.count(); _s++) {
            var _slot = _slots.get(_s);
            if (_slot.item != undefined && _slot.count > 0) { _total += _slot.item.bin_value() * _slot.count; }
        }
    }
    return _total;
}

// Host: who put what into the bin: `now` = { <item>: { n, v } } as last looked at,
// `own` = { <item>: { <owner>: n } }, the owner "host" or a farmhand's id.
function mt_money_bin_state() {
    var _m = mt_money_state();
    if (!is_struct(_m[$ "bin"]) || !is_struct(_m.bin[$ "now"]) || !is_struct(_m.bin[$ "own"])) { _m.bin = { now: {}, own: {} }; }
    return _m.bin;
}

function mt_money_bin_contents() {
    var _out = {};
    var _bins = shipping_bins();
    for (var _b = 0; _b < _bins.count(); _b++) {
        var _slots = _bins.get(_b).inventory.slots;
        for (var _s = 0; _s < _slots.count(); _s++) {
            var _slot = _slots.get(_s);
            if (_slot.item == undefined || _slot.count <= 0) { continue; }
            var _v = _slot.item.bin_value();
            var _key = _slot.item.pretty_print();      // as the game's own summary counts them
            if (_out[$ _key] == undefined) { _out[$ _key] = { n: 0, v: _v }; }
            _out[$ _key].n += _slot.count;
        }
    }
    return _out;
}

// Host: whatever changed in the bin since the last look was `_who`. Called for the host
// itself before anything else changes it, and for a farmhand after its change went in.
function mt_money_bin_changed(_who) {
    if (!mt_is_host() && mt_farm_is_farmhand()) { return; }
    var _s = mt_money_bin_state();
    var _now = mt_money_bin_contents();
    mt_money_bin_note(_s, _now, _who);
    _s.now = _now;
}

// The counting on its own (tested in unit_pure_logic).
function mt_money_bin_note(_s, _now, _who) {
    var _keys = struct_get_names(_now);
    for (var _i = 0; _i < array_length(_keys); _i++) {
        var _k = _keys[_i];
        var _more = _now[$ _k].n - (_s.now[$ _k] == undefined ? 0 : _s.now[$ _k].n);
        if (_more > 0) {
            if (_s.own[$ _k] == undefined) { _s.own[$ _k] = {}; }
            _s.own[$ _k][$ _who] = (_s.own[$ _k][$ _who] ?? 0) + _more;
        } else if (_more < 0) { mt_money_bin_taken(_s, _k, -_more, _who); }
    }
    var _old = struct_get_names(_s.now);
    for (var _j = 0; _j < array_length(_old); _j++) {
        if (_now[$ _old[_j]] == undefined && _s.own[$ _old[_j]] != undefined) { struct_remove(_s.own, _old[_j]); }
    }
}

// Taken out again: one's own first, then somebody else's.
function mt_money_bin_taken(_s, _key, _count, _who) {
    var _of = _s.own[$ _key];
    if (_of == undefined) { return; }
    var _owners = struct_get_names(_of);
    for (var _pass = 0; _pass < 2; _pass++) {
        for (var _i = 0; _i < array_length(_owners); _i++) {
            var _o = _owners[_i];
            if ((_o == _who) != (_pass == 0) || _count <= 0) { continue; }
            var _n = min(_count, _of[$ _o]);
            _of[$ _o] -= _n;
            _count -= _n;
        }
    }
}

// { <owner>: gold } of what lies in the bin; what nobody is known for is the host's.
function mt_money_bin_owners(_s) {
    var _out = { host: 0 };
    var _keys = struct_get_names(_s.now);
    for (var _i = 0; _i < array_length(_keys); _i++) {
        var _e = _s.now[$ _keys[_i]];
        var _left = _e.n;
        var _of = _s.own[$ _keys[_i]] ?? {};
        var _owners = struct_get_names(_of);
        for (var _j = 0; _j < array_length(_owners); _j++) {
            var _o = _owners[_j];
            if (_o == "host") { continue; }
            var _n = min(_left, _of[$ _o]);
            _left -= _n;
            if (_n > 0) { _out[$ _o] = (_out[$ _o] ?? 0) + _n * _e.v; }
        }
        _out.host += _left * _e.v;
    }
    return _out;
}

// Whether a changed object that came in is a shipping bin.
function mt_money_is_bin(_t, _d) {
    if (_t != "wo" || !is_struct(_d[$ "o"])) { return false; }
    var _oid = try_string_to_object_id(_d.o[$ "object_id"]);
    if (_oid == undefined) { return false; }
    var _chest = NODE_PROTOTYPES[_oid][$ "interaction_chest"];
    return _chest != undefined && _chest.shipping_bin == true;
}

// ui.menu_opened: the summary of the host (or of its owner alone) is about to sell the bin.
function mt_money_on_menu(_ctx) {
    try { if (ARI != undefined && ANCHOR.get_menu(Menu.Eod) != undefined && !mt_farm_is_farmhand()) { mt_money_bin_changed("host"); } }
    catch (_e) { mmapi_warn_rate_limited("mt_bin_owners", MT_MOD, "could not look who shipped what: " + string(_e)); }
}

// The game has just sold the bin here: who is to be paid what, and an empty bin.
function mt_money_bin_sold() {
    var _m = mt_money_state();
    var _owners = mt_money_bin_owners(mt_money_bin_state());
    _m.bin = { now: {}, own: {} };
    return _owners;
}

// The host's part is what the bin brought (`_total`) without everyone else's.
function mt_money_bin_rest(_owners, _total) {
    var _names = struct_get_names(_owners);
    for (var _i = 0; _i < array_length(_names); _i++) { if (_names[_i] != "host") { _total -= _owners[$ _names[_i]]; } }
    _owners.host = max(0, _total);
}

// Host: the share of every player online, by player number. The farmhands who are not
// here find theirs in the ledger.
function mt_money_bin_shares(_owners, _total, _day) {
    var _rt = __mt_rt();
    var _m = mt_money_state();
    var _shares = {};
    mt_money_bin_rest(_owners, _total);
    _m.share_fh = {};
    for (var _i = 0; _i < array_length(_rt.peer_ids); _i++) {
        var _pid = string(_rt.peer_ids[_i]);
        var _fh = _m.peer_fhid[$ _pid];
        _shares[$ _pid] = 0;
        if (_fh != undefined) { _m.share_fh[$ _pid] = _fh; }
        if (_fh == undefined || _fh == "host" || _owners[$ _fh] == undefined) { continue; }
        _shares[$ _pid] = _owners[$ _fh];
        struct_remove(_owners, _fh);
    }
    _shares[$ string(_rt.self_id)] = mt_money_pay_absent(_owners, _day);
    return _shares;
}

// Host: note what farmhands who are away have earned. Returns what is left for the host.
function mt_money_pay_absent(_owners, _day) {
    var _m = mt_money_state();
    var _host = _owners[$ "host"] ?? 0;
    var _names = struct_get_names(_owners);
    for (var _i = 0; _i < array_length(_names); _i++) {
        var _fh = _names[_i];
        var _gold = _owners[$ _fh];
        if (_fh == "host" || _gold <= 0) { continue; }
        var _e = _m.ledger[$ _fh];
        // Banned, or unknown to the farm: nobody would ever fetch it.
        if (_e == undefined || mt_farm_is_banned(_fh, "")) { _host += _gold; continue; }
        if (is_struct(_e[$ "owed"]) && _e.owed.day != _day) { mt_money_settle_owed(_e); }
        // Settling needs the gold known; without it the older share waits with this one.
        _e.owed = { day: _day, share: _gold + (is_struct(_e[$ "owed"]) ? _e.owed.share : 0) };
        mt_log("shipping: " + string(_gold) + "g kept for " + string(_e[$ "name"]));
    }
    return _host;
}

// --- night and morning ----------------------------------------------------------------

// `ng` arrived (or the host started the night): remember this player's share.
function mt_money_on_night(_day, _bin, _shares) {
    var _rt = __mt_rt();
    var _m = mt_money_state();
    var _share = is_struct(_shares) ? (_shares[$ string(_rt.self_id)] ?? 0) : 0;
    _m.plan = { day: _day, bin: _bin, share: _share };
    _m.night_shares = _shares;   // host: for a wallet switch in the morning (X30)
    mt_money_note_owed(_day, _shares);
}

// Host: a farmhand pays itself its share in its own morning. Until it says so
// (`gr` with `pd`), the share is noted in its ledger entry, saved with the
// farm: a farmhand that quits or crashes at the summary gets it when it is back.
function mt_money_note_owed(_day, _shares) {
    var _m = mt_money_state();
    if (!mt_is_host() || _m.mode != "separate" || !is_struct(_shares)) { return; }
    var _pids = struct_get_names(_m.peer_fhid);
    for (var _i = 0; _i < array_length(_pids); _i++) {
        var _share = _shares[$ _pids[_i]];
        var _e = _m.ledger[$ _m.peer_fhid[$ _pids[_i]]];
        if (_e == undefined) { continue; }
        if (is_struct(_e[$ "owed"]) && _e.owed.day != _day && is_numeric(_e[$ "gold"])) {
            // Still open from an earlier night: pay it before noting this one.
            mt_money_send_gold(real(_pids[_i]), _e, mt_money_settle_owed(_e));
        }
        if (is_numeric(_share) && _share > 0) { _e.owed = { day: _day, share: _share }; }
    }
}

// Host: put an unpaid share into the ledger. Returns what was added
// ({ day, share }) or undefined.
function mt_money_settle_owed(_e) {
    var _o = _e[$ "owed"];
    if (_o == undefined || !is_numeric(_e[$ "gold"])) { return undefined; }
    struct_remove(_e, "owed");
    if (!is_struct(_o) || !is_numeric(_o[$ "share"])) { return undefined; }
    _e.gold += _o.share;
    mt_log("shipping share of " + string(_o.share) + "g credited to " + string(_e[$ "name"]));
    return _o;
}

// Host: tell a farmhand its gold in the ledger, and how much of it is a share
// just added there (`cr`) and of which night (`cd`): its own game may have paid
// that one, or gold may have changed there meanwhile.
function mt_money_send_gold(_to, _e, _credit) {
    var _msg = { t: "gm", mode: "separate", gold: _e.gold };
    if (_credit != undefined) { _msg.cr = _credit.share; _msg.cd = _credit.day; }
    mt_send(_to, _msg);
}

// Host, in its morning: a farmhand that came back during the summary with a new
// game was not at its own summary any more, so nothing there pays it.
function mt_money_settle_late(_m) {
    var _late = struct_get_names(_m.peer_late);
    for (var _i = 0; _i < array_length(_late); _i++) {
        var _fh = _m.peer_fhid[$ _late[_i]];
        var _e = _fh == undefined ? undefined : _m.ledger[$ _fh];
        if (_e == undefined || _m.mode != "separate") { continue; }
        var _credit = mt_money_settle_owed(_e);
        if (_credit != undefined) { mt_money_send_gold(real(_late[_i]), _e, _credit); }
    }
    _m.peer_late = {};
}

// Guest: tell the host of a change of the shared wallet. Kept for a while: the
// connection may already be dead, and then the host names the last one it got.
function mt_money_send_change(_value) {
    var _m = mt_money_state();
    // Counted for this game process: the host remembers it by that.
    __mt_rt().money_seq = (__mt_rt()[$ "money_seq"] ?? 0) + 1;
    _m.seq = __mt_rt().money_seq;
    if (_m[$ "sent_changes"] == undefined) { _m.sent_changes = []; }
    array_push(_m.sent_changes, { q: _m.seq, a: _value });
    while (array_length(_m.sent_changes) > 100) { array_delete(_m.sent_changes, 0, 1); }
    mt_send(MT_TO_HOST, { t: "gd", a: _value, q: _m.seq });
}

// Guest, back in the session: the sum of the changes the host never got.
function mt_money_lost_changes(_last) {
    var _list = mt_money_state()[$ "sent_changes"] ?? [];
    var _sum = 0;
    if (!is_numeric(_last)) { return 0; }
    for (var _i = 0; _i < array_length(_list); _i++) { if (_list[_i].q > _last) { _sum += _list[_i].a; } }
    return _sum;
}

// Guest: whether the host's ledger may still hold `_gold` because a later report
// was lost: the last report, or one of the 40 seconds before the connection went.
function mt_money_was_reported(_gold) {
    var _m = mt_money_state();
    if (_gold == _m[$ "known_ledger"]) { return true; }
    var _list = _m[$ "drop_reports"] ?? [];
    for (var _i = 0; _i < array_length(_list); _i++) { if (_list[_i].g == _gold) { return true; } }
    return false;
}

function mt_money_note_report(_gold) {
    var _m = mt_money_state();
    var _f = __mt_rt().frame;
    if (_m[$ "reports"] == undefined) { _m.reports = []; }
    array_push(_m.reports, { g: _gold, f: _f });
    // The newest one from before the window is what the host surely has.
    while (array_length(_m.reports) > 1 && _f - _m.reports[1].f > 2400) { array_delete(_m.reports, 0, 1); }
}

// player.gold_delta filter: hold back the local bin payout while others are online.
function mt_money_filter_gold(_value, _ctx) {
    if (_value == undefined) { return undefined; }
    var _m = mt_money_state();
    if (_m.paying || ARI == undefined) { return undefined; }
    if (!mt_night_active()) { return mt_money_sold_alone(_value); }
    if (!_m.cancelled && ARI.end_of_day_sequence == true) {
        // The first change during the overnight summary is the shipping bin's.
        _m.cancelled = true;
        _m.local_bin = _value;
        if (mt_is_host()) { _m.bin_sold = mt_money_bin_sold(); }
        return 0;
    }
    if (_m.mode == "shared") {
        if (mt_is_host()) { return max(_value, -ARI.gold); }    // the host's gold is the ledger
        if (_value != 0) {
            mt_money_send_change(_value);
        }
        // A spend lowers the local mirror at once, so the next check in the
        // shop already sees it (X1); the host's balance corrects it.
        if (_value < 0 && ARI.gold > 0) { return max(_value, -ARI.gold); }
        return 0;       // applied when the host's balance comes back
    }
    return undefined;
}

// The host plays a night alone: what farmhands had put in is theirs all the same.
function mt_money_sold_alone(_value) {
    var _m = mt_money_state();
    if (mt_farm_is_farmhand() || _m.mode != "separate" || ARI.end_of_day_sequence != true || _m[$ "alone_day"] == CALENDAR.time) { return undefined; }
    _m.alone_day = CALENDAR.time;
    if (array_length(struct_get_names(_m.ledger)) == 0) { return undefined; }
    try {
        var _owners = mt_money_bin_sold();
        mt_money_bin_rest(_owners, _value);
        return _owners.host == _value ? undefined : mt_money_pay_absent(_owners, CALENDAR.time);
    } catch (_e) {
        mmapi_warn_rate_limited("mt_bin_alone", MT_MOD, "could not pay the farmhands for the bin: " + string(_e));
        return undefined;
    }
}

// game.new_day: the morning is in place, pay this player's share once.
function mt_money_on_new_day(_ctx) {
    var _m = mt_money_state();
    mt_money_pay_share();
    if (mt_is_host()) { mt_money_settle_late(_m); }
    if (mt_is_host() && _m.pending != "") {
        if (_m.pending == "shared") { mt_money_add_planned_shares(_m); }
        mt_money_apply_mode(_m.pending);
    }
    _m.night_shares = undefined;
    _m.bin_sold = undefined;
}

// Host: a guest pays itself its share in its own morning and reports it later.
// A switch to the shared wallet made now would pool the gold from before the
// night and lose that share, so put the planned shares of the farmhands online
// into the ledger first (X30).
function mt_money_add_planned_shares(_m) {
    var _shares = _m[$ "night_shares"];
    if (!is_struct(_shares)) { return; }
    var _pids = struct_get_names(_m.peer_fhid);
    for (var _i = 0; _i < array_length(_pids); _i++) {
        var _share = _shares[$ _pids[_i]];
        var _e = _m.ledger[$ _m.peer_fhid[$ _pids[_i]]];
        // Without `owed` its report already holds the share.
        if (is_numeric(_share) && _e != undefined && is_numeric(_e[$ "gold"]) && _e[$ "owed"] != undefined) {
            _e.gold += _share;
            struct_remove(_e, "owed");
        }
    }
}

function mt_money_pay_share() {
    var _m = mt_money_state();
    if (!_m.cancelled && !_m.synced && mt_farm_is_farmhand()) {
        // A night this farmhand's game ran without the host paid it the whole
        // bin, which the host sold too: once back, the ledger is right.
        _m.known_ledger = undefined;
        _m.drop_reports = [];
        _m.sent_changes = [];
        _m.drop_shared = false;
    }
    if (!_m.cancelled && _m.plan == undefined) { return; }
    var _share = 0;                 // nobody planned it (the host left): the items stay in the host's bin
    var _bin = _m.local_bin;
    var _day = -2;
    // The host's own summary has emptied the bin: it gets all of it.
    // Also when it has just lost its own server (nobody is host then).
    var _alone = _m.plan == undefined && _m.cancelled && !mt_farm_is_farmhand();
    if (_alone) {
        _share = _bin;
        if (_m.mode == "separate" && is_struct(_m[$ "bin_sold"])) {
            mt_money_bin_rest(_m.bin_sold, _bin);
            _share = mt_money_pay_absent(_m.bin_sold, CALENDAR.time);
        }
    }
    if (_m.plan != undefined) { _share = _m.plan.share; _bin = _m.plan.bin; _day = _m.plan.day; }
    // A guest whose wallet became shared this morning already has its share in
    // the host's balance (X30).
    if (!mt_is_host() && _m.mode == "shared") { _share = 0; }
    var _cancelled = _m.cancelled;
    _m.plan = undefined;
    _m.cancelled = false;
    _m.local_bin = 0;
    if ((_day == _m.paid_day && !_alone) || !_cancelled) { return; }   // never twice, never without a held payout
    if (!_alone) { _m.paid_day = _day; }
    _m.last_share = _share;
    try {
        _m.paying = true;
        if (!_m.synced) { _m.paid_unsynced = true; }
        ARI.modify_gold(_share);
    } catch (_e) {
        mmapi_warn_rate_limited("mt_money_pay", MT_MOD, "could not pay the shipping share: " + string(_e));
    }
    _m.paying = false;
    mt_log("shipping: " + string(_bin) + "g, share " + string(_share) + "g");
}

function mt_money_dev_state() {
    var _m = mt_money_state();
    return { mode: _m.mode, pending: _m.pending, cancelled: _m.cancelled, paid_day: _m.paid_day, last_share: _m.last_share, planned: _m.plan != undefined };
}


// --- wallet modes ------------------------------------------------------------------------

function mt_money_shared() {
    return mt_night_active() && mt_money_state().mode == "shared";
}

// Host: ask for a wallet mode; it takes effect at the next morning.
function mt_money_request_mode(_mode) {
    if (!mt_is_host()) { return; }
    var _m = mt_money_state();
    _m.pending = (_mode == _m.mode) ? "" : _mode;
    mt_ui_toast(_m.pending == "" ? "Money stays " + _m.mode : "Money becomes " + _mode + " tomorrow morning");
}

// Host: switch now (used at the morning, and by tests). Every farmhand of the
// farm takes part, online or not (DESIGN.md section 6).
function mt_money_apply_mode(_mode) {
    if (!mt_is_host()) { return; }
    mt_money_switch(_mode);
}

function mt_money_is_online(_fh) {
    var _m = mt_money_state();
    var _pids = struct_get_names(_m.peer_fhid);
    for (var _i = 0; _i < array_length(_pids); _i++) { if (_m.peer_fhid[$ _pids[_i]] == _fh) { return true; } }
    return false;
}

// The switch itself, also used before hosting starts (Host settings), when no
// farmhand is online: the ledger still includes every farmhand of the farm.
function mt_money_switch(_mode) {
    var _rt = __mt_rt();
    var _m = mt_money_state();
    if (_mode == _m.mode || ARI == undefined) { return; }
    var _fhids = struct_get_names(_m.ledger);
    _m.paying = true;
    if (_mode == "shared") {
        var _sum = ARI.gold;
        for (var _g = 0; _g < array_length(_fhids); _g++) {
            var _e = _m.ledger[$ _fhids[_g]];
            if (!mt_money_is_online(_fhids[_g])) { mt_money_settle_owed(_e); }
            // Gold not reported yet joins the pool when the report arrives.
            if (!is_numeric(_e[$ "gold"])) { continue; }
            _sum += _e.gold;
            _e.gold = 0;
        }
        _m.mode = "shared";
        // Whoever is here now is known, with no change of the pool sent yet.
        if (_m[$ "changes_got"] == undefined) { _m.changes_got = {}; }
        var _here = struct_get_names(_m.peer_fhid);
        for (var _hi = 0; _hi < array_length(_here); _hi++) {
            var _hf = _m.peer_fhid[$ _here[_hi]];
            var _hr = _m.peer_run[$ _here[_hi]] ?? "";
            if (_m.changes_got[$ _hf] == undefined || _m.changes_got[$ _hf].run != _hr) { _m.changes_got[$ _hf] = { run: _hr, q: 0 }; }
        }
        ARI.set_gold(_sum);
        _m.balance_sent = _sum;
        mt_send(MT_TO_ALL, { t: "gm", mode: "shared", gold: _sum });
    } else {
        var _ids = ["host"];
        for (var _h = 0; _h < array_length(_fhids); _h++) {
            // Nothing for somebody who can never fetch it.
            if (!mt_farm_is_banned(_fhids[_h], "")) { array_push(_ids, _fhids[_h]); }
        }
        var _shares = mt_money_split(ARI.gold, _ids, "host");
        _m.mode = "separate";
        ARI.set_gold(_shares[$ "host"] ?? 0);
        for (var _k = 0; _k < array_length(_fhids); _k++) {
            _m.ledger[$ _fhids[_k]].gold = _shares[$ _fhids[_k]] ?? 0;
        }
        _m.balance_sent = -1;
        // Online farmhands get their share now; offline ones when they next join.
        for (var _i = 0; _i < array_length(_rt.peer_ids); _i++) {
            var _pid = _rt.peer_ids[_i];
            var _fh = _m.peer_fhid[$ string(_pid)];
            if (_fh != undefined && _m.ledger[$ _fh] != undefined) {
                mt_send(_pid, { t: "gm", mode: "separate", gold: _m.ledger[$ _fh].gold });
            }
        }
    }
    _m.paying = false;
    _m.pending = "";
    mt_log("money is now " + _m.mode);
}

// Guest: the host told us the mode and our gold (on joining, or a switch).
function mt_money_on_mode(_d) {
    var _m = mt_money_state();
    var _was_synced = _m.synced && _m.mode == "separate";
    _m.mode = _d[$ "mode"] == "shared" ? "shared" : "separate";
    // A shipping share the host just added: this game's gold lacks it, unless it
    // paid that night's share itself.
    var _credit = is_numeric(_d[$ "cr"]) ? _d.cr : 0;
    var _missing = _credit != 0 && _d[$ "cd"] != _m.paid_day ? _credit : 0;
    // The first answer of a session carries the ledger's gold. If this game was
    // paid its shipping share while the host did not know it yet (the hello
    // came late), that gold is older than ours: report ours instead (X33).
    var _stale = _m.mode == "separate" && !_m.synced && _m[$ "paid_unsynced"] == true;
    // Gold spent or earned while the session was down is this game's: the
    // host's answer is the balance it knew before the drop, unless a wallet
    // switch changed it meanwhile (X33).
    if (!_stale && _m.mode == "separate" && !_m.synced && ARI != undefined && is_numeric(_d[$ "gold"])
        && is_numeric(_m[$ "known_ledger"]) && mt_money_was_reported(_d.gold - _credit) && ARI.gold != _d.gold - _credit) {
        _stale = true;
    }
    // In a running session this game's gold is the newer one.
    if (_credit != 0 && _was_synced) { _stale = true; }
    _m.paid_unsynced = false;
    // Shared wallet: what this game spent or earned while the session was down
    // is a change of the pool. Send it as a `gd` once the pool is applied (X33).
    var _offline = 0;
    if (_m.mode == "shared" && !_m.synced && _m[$ "drop_shared"] == true && ARI != undefined && is_numeric(_m[$ "drop_gold"])) {
        _offline = ARI.gold - _m.drop_gold + mt_money_lost_changes(_d[$ "sq"]);
    }
    if (!_m.synced) { _m.sent_changes = []; }       // the lost ones are sent again below, as one
    _m.drop_shared = false;
    if (_stale) {
        _m.synced = true;
        _m.gold_reported = -1;
        if (_missing != 0 && ARI != undefined) {
            _m.paying = true;
            ARI.modify_gold(_missing);
            _m.paying = false;
        }
        mt_money_report_now();
        return;
    }
    if (is_numeric(_d[$ "gold"]) && _d.gold >= 0 && ARI != undefined) {
        // The ledger's gold replaces this game's, and a share it held with it:
        // one credited later is missing here again.
        if (!_m.synced) { _m.paid_day = -1; }
        _m.paying = true;
        ARI.set_gold(_d.gold);
        _m.paying = false;
    }
    _m.synced = true;
    if (_offline != 0) {
        mt_money_send_change(_offline);
        _m.paying = true;
        ARI.set_gold(max(0, ARI.gold + _offline));
        _m.paying = false;
    }
    if (is_numeric(_d[$ "gold"])) {
        _m.gold_reported = ARI != undefined ? ARI.gold : -1;
        _m.reports = [];
        if (ARI != undefined && _m.mode == "separate") { mt_money_note_report(ARI.gold); }
    } else {
        // The host does not know our gold yet: report it right away, before
        // any later switch of the wallet reaches us (R3).
        _m.gold_reported = -1;
        mt_money_report_now();
    }
}

// Guest: the host is back with another day of its farm (it quit without sleeping).
// What this game did since belongs to a day that is gone; the ledger is right.
function mt_money_other_world(_owed_day) {
    var _m = mt_money_state();
    _m.known_ledger = undefined;
    _m.drop_reports = [];
    _m.drop_shared = false;
    _m.paid_unsynced = false;
    _m.sent_changes = [];
    __mt_rt().tree_got = undefined;
    __mt_rt().rank_owed = undefined;
    if (_m.plan != undefined && _m.plan.day != _owed_day) { _m.plan = undefined; }
}

// The session ended. Leaving never moves gold: nothing is restored.
function mt_money_reset() {
    var _m = mt_money_state();
    if (_m.synced && ARI != undefined) {
        if (_m.gold_reported >= 0) { _m.known_ledger = _m.gold_reported; }
        _m.drop_reports = _m[$ "reports"] ?? [];
        _m.reports = [];
        _m.drop_gold = ARI.gold;
        _m.drop_shared = _m.mode == "shared";
    }
    if (mt_farm_is_farmhand()) {
        // A farmhand's wallet mode comes from the host each session.
        _m.mode = "separate";
    }
    // A host's requested wallet switch (_m.pending) is kept over a session reset:
    // it applies at the next morning with others online. Guests never set it.
    _m.synced = false;
    _m.peer_fhid = {};
    _m.peer_run = {};
    _m.peer_late = {};
    _m.gold_reported = -1;
    _m.balance_sent = -1;
}

// Host: a player's `hi` says which farmhand it is. On the first one this
// session, tell it the wallet mode and its gold from the ledger.
function mt_money_on_hello(_peer, _d) {
    var _m = mt_money_state();
    if (!mt_is_host()) { return; }
    var _fh = _d[$ "fh"];
    if (!is_string(_fh) || _fh == "" || string_length(_fh) > 40) { return; }
    var _key = string(_peer.id);
    if (_m.peer_fhid[$ _key] == _fh) { return; }      // a repeated hello (after the night)
    // The same farmhand save in two games would report into one balance (R7).
    // The same game under a new number is a reconnect whose old connection is
    // not known to be gone yet: only another game is a second copy.
    var _run = is_string(_d[$ "run"]) ? _d.run : "";
    var _others = struct_get_names(_m.peer_fhid);
    for (var _i = 0; _i < array_length(_others); _i++) {
        var _other = _others[_i];
        if (_other == _key || _m.peer_fhid[$ _other] != _fh) { continue; }
        if (_run != "" && _m.peer_run[$ _other] == _run) {
            struct_remove(_m.peer_fhid, _other);
            struct_remove(_m.peer_run, _other);
        } else if (mt_peer(real(_other)) != undefined) {
            mt_warn("player " + _key + " uses a farmhand that is already playing; refused");
            mt_send(_peer.id, { t: "gm", dup: true });
            return;
        }
    }
    _m.peer_fhid[$ _key] = _fh;
    _m.peer_run[$ _key] = _run;
    var _e = _m.ledger[$ _fh];
    mt_bag_tell(_peer.id, _e);
    // Back without having been paid its share of a night, and its game is not
    // about to (`pl`): the ledger gets it now. Not while that night still runs
    // here: the player is then held and gets the announcement again (X39).
    var _nt = mt_night_state();
    var _credit = undefined;
    if (_e != undefined && _d[$ "pl"] != 1) {
        if (_nt.gate_open && is_struct(_e[$ "owed"]) && _e.owed.day == _nt.day) { _m.peer_late[$ _key] = true; }
        else { _credit = mt_money_settle_owed(_e); }
    }
    // An entry without `gold` is a farmhand whose first report is on its way.
    if (_m.mode == "shared") {
        // A new farmhand joins the shared wallet with nothing of its own.
        if (_e == undefined) { _e = { gold: 0 }; _m.ledger[$ _fh] = _e; }
        _e.name = string(_peer.name);
        // `sq`: the last change of it this game process sent that arrived.
        if (_m[$ "changes_got"] == undefined) { _m.changes_got = {}; }
        var _got = _m.changes_got[$ _fh];
        var _known_run = _got != undefined && _got.run == _run;
        mt_send(_peer.id, { t: "gm", mode: "shared", gold: ARI.gold, sq: _known_run ? _got.q : undefined });
        // From here on this process is known: none so far.
        if (!_known_run) { _m.changes_got[$ _fh] = { run: _run, q: 0 }; }
    } else if (_e != undefined && is_numeric(_e[$ "gold"])) {
        _e.name = string(_peer.name);
        mt_money_send_gold(_peer.id, _e, _credit);
    } else {
        // Unknown farmhand (new, or from 1.3): it starts at its current gold,
        // which it reports as soon as this `gm` arrives.
        if (_e == undefined) { _e = {}; _m.ledger[$ _fh] = _e; }
        _e.name = string(_peer.name);
        mt_send(_peer.id, { t: "gm", mode: "separate" });
    }
}

// A player left: its number may be handed out again (R9).
function mt_money_on_leave(_id) {
    var _m = mt_money_state();
    var _key = string(_id);
    if (struct_exists(_m.peer_fhid, _key)) { struct_remove(_m.peer_fhid, _key); }
    if (struct_exists(_m.peer_run, _key)) { struct_remove(_m.peer_run, _key); }
    if (struct_exists(_m.peer_late, _key)) { struct_remove(_m.peer_late, _key); }
}

// Guest: report our gold to the host's ledger now (before saving or leaving).
function mt_money_report_now() {
    var _rt = __mt_rt();
    var _m = mt_money_state();
    if (!_rt.online || mt_is_host() || !_m.synced || _m.mode != "separate" || ARI == undefined) { return; }
    _m.gold_reported = ARI.gold;
    mt_money_note_report(ARI.gold);
    mt_send(MT_TO_HOST, { t: "gr", g: ARI.gold, fh: mt_farm_fhid(), pd: _m.paid_day });
}

function mt_money_on_message(_peer, _t, _d) {
    var _rt = __mt_rt();
    var _m = mt_money_state();
    switch (_t) {
        case "gd":      // guest -> host: a change of the shared balance
            if (!mt_is_host() || _m.mode != "shared") { break; }
            // Any player can send this: ignore anything that is not a sane amount.
            if (!is_numeric(_d[$ "a"]) || abs(_d.a) > 100000000 || _d.a != floor(_d.a)) { break; }
            var _amt = _d.a;
            // Told again even if another player's change cancels this one out:
            // the sender has already changed its own copy.
            _m.balance_sent = undefined;
            // X1: a refused spend left the goods with the buyer. It is a debt,
            // taken from what that player earns next in the shared wallet.
            // Kept in the farmhand's ledger entry, so with the farm: neither a new
            // player number nor a restart of the host forgives it.
            var _who = _m.peer_fhid[$ string(_peer.id)] ?? ("#" + string(_peer.id));
            if (is_numeric(_d[$ "q"])) {
                if (_m[$ "changes_got"] == undefined) { _m.changes_got = {}; }
                _m.changes_got[$ _who] = { run: _m.peer_run[$ string(_peer.id)] ?? "", q: _d.q };
            }
            if (_m.ledger[$ _who] == undefined) { _m.ledger[$ _who] = { name: string(_peer.name) }; }
            var _own = _m.ledger[$ _who];
            var _debt = is_numeric(_own[$ "debt"]) ? _own.debt : 0;
            if (_amt > 0 && _debt > 0) {
                var _take = min(_amt, _debt);
                _own.debt = _debt - _take;
                _amt -= _take;
            }
            if (ARI.gold + _amt < 0) {
                _own.debt = _debt - _amt;
                mt_send(_peer.id, { t: "gx", q: _d[$ "q"] });
                _m.balance_sent = -1;     // the guest lowered its mirror: tell it the real balance
            } else if (_amt != 0) {
                _m.paying = true;
                ARI.modify_gold(_amt);
                _m.paying = false;
            }
            break;
        case "gx":
            if (_peer.id == _rt.host_id) { mt_ui_toast("Not enough shared gold: the cost comes out of your next earnings"); }
            break;
        case "gb":      // host -> all: the shared balance
            if (_peer.id != _rt.host_id || _m.mode != "shared" || !is_numeric(_d[$ "b"])) { break; }
            _m.paying = true;
            ARI.set_gold(_d.b);
            _m.paying = false;
            break;
        case "gm":
            if (_peer.id != _rt.host_id) { break; }
            if (_d[$ "dup"] == true) { mt_farm_already_playing(); break; }
            mt_money_on_mode(_d);
            break;
        case "gr":      // guest -> host: own gold, into the ledger
            if (!mt_is_host()) { break; }
            if (!is_numeric(_d[$ "g"]) || _d.g < 0 || _d.g > 1000000000 || _d.g != floor(_d.g)) { break; }
            var _fh = _m.peer_fhid[$ string(_peer.id)];
            if (_fh == undefined || (_d[$ "fh"] != undefined && _d.fh != _fh)) { break; }
            var _e = _m.ledger[$ _fh];
            if (_e == undefined) { _e = { name: string(_peer.name) }; _m.ledger[$ _fh] = _e; }
            if (is_struct(_e[$ "owed"]) && _d[$ "pd"] == _e.owed.day) { struct_remove(_e, "owed"); }
            if (_m.mode == "separate") {
                _e.gold = _d.g;
            } else if (!is_numeric(_e[$ "gold"])) {
                // First report of a farmhand, overtaken by the switch to the
                // shared wallet: its gold belongs in the pool.
                _e.gold = 0;
                _m.paying = true;
                ARI.modify_gold(_d.g);
                _m.paying = false;
            }
            break;
    }
}

// Per frame while online with others.
function mt_money_tick() {
    var _rt = __mt_rt();
    var _m = mt_money_state();
    if (!mt_night_active() || ARI == undefined) { return; }
    if (mt_is_host()) {
        if (_m.mode == "shared" && ARI.gold != _m.balance_sent) {
            _m.balance_sent = ARI.gold;
            mt_send(MT_TO_ALL, { t: "gb", b: ARI.gold });
        }
    } else if (_m.synced && _m.mode == "separate" && ARI.gold != _m.gold_reported && _rt.frame % 30 == 0) {
        mt_money_report_now();
    }
}

// Dev / test view of the wallet ledger.
function mt_money_ledger_dev() {
    var _m = mt_money_state();
    return { mode: _m.mode, gold: ARI.gold, farmhands: _m.ledger, peers: _m.peer_fhid, runs: _m.peer_run, fhid: mt_farm_fhid(), synced: _m.synced };
}
