// Mistria Together - MtDev.gml (release build): the developer test hooks are
// not shipped. tools/package-mod.sh puts this stub in place of the real file;
// the real MtDev.gml is only used by the test rig (tools/rig.sh).
// SPDX-License-Identifier: GPL-3.0-or-later

function mt_dev_state() {
    return { mode: "" };
}

function mt_dev_lan(_lan) {
    return _lan;
}

function mt_dev_steam(_steam) {
    return _steam;
}

function mt_dev_on_title(_ctx) {
}

function mt_dev_holds_apply() {
    return false;
}

function mt_dev_check_apply_throws() {
}

function mt_dev_check_tick(_part) {
}

function mt_dev_corrupts_batch() {
    return false;
}

function mt_dev_check_ghost_draw() {
}

function mt_dev_fails_write(_name) {
    return false;
}

function mt_dev_snapshot_data(_loc, _data) {
    return _data;
}

function mt_dev_holds_change(_peer, _t, _d) {
    return false;
}

function mt_dev_note(_text) {
}

function mt_dev_tick() {
}

function mt_dev_escape() {
    return false;
}

function mt_dev_people(_real) { return _real; }
