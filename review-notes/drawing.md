# Review: how other players are drawn (MtPlayers.gml, MtUi.gml)

Read-only review of the code; nothing was run. Game scripts: v1.0.8 extract.

## 1. After one fishing cast a ghost's animations no longer loop (bug, high confidence)
- `mod/mt/gml/MtPlayers.gml` `mt_ghost_set_pose`: on `FishCast` calls `_par.set_base_hold_on_last_frame()`; nothing ever calls `set_base_loop()`.
- `PlayerAnimationRuntime.set_animation` / `PlayerAnimator.set_animation` do not reset `end_behavior` (PlayerAnimationRuntime.gml:128-165, :623-638), so every later base animation on that ghost holds its last frame. The game itself always pairs hold with `set_base_loop` (AriFsm.gml:937, :1556, :1791, :3521, :3802).
- Steps: farmhand casts once in view of the host, then walks / stands.
- Effect: idle is frozen on the last frame until the ghost is destroyed (room change); walk/run plays once, sticks, and only moves when the `off > 1` frame nudge fires (jerky legs).
- Fix, in `if (_a != _g.mt_anim)` before `set_animation(_a)`: `_par.set_base_loop();`
- Test idea: dev state reports ghost `par.slots[BaseArmLeft].base.end_behavior`; `fish` cast on guest, then walk; expect Loop on host's ghost (or `base_current_frame_index` changing over 1 s of idle).

## 2. Frozen / held animations play on and loop on the ghost (bug, high confidence from code; extends 1)
- `MtPlayers.gml` pose carries `a`, `f` only. The game freezes (`par_anim_spd = 0`: tool charge AriFsm.gml:3343, fishing windup :3552, hold-to-use :2127, kiss :1236) or holds the last frame (`set_base_hold_on_last_frame`: faint/death :1759, hurt obj_ari.gml:2072, ChargeHoe :3264, teleport Celebrate AriUtils.gml:437). The ghost runs all of them at normal speed, looping.
- Effect: a charged tool swings over and over on others' screens; a fainted player keeps falling; the fishing windup plays the whole cast (then, via the one special case, holds it) before the player releases. The 30-frame keepalive `f` nudge makes it twitch.
- Same for a sender paused by a menu mid-walk (obj_ari.gml:1805 stops its animation): the copy walks on the spot.
- Fix (also replaces fix 1 and the FishCast special case). Sender:
  `_pose.ah = (_par.slots[AnimationSlot.BaseArmLeft].base.end_behavior == PlayerAnimationEndBehavior.HoldLastFrame) ? 1 : 0;`
  `_pose.az = (_ari.par_anim_spd == 0 || non_cutscene_pause()) ? 1 : 0;`
  add both to the "unchanged" comparison, the buffer push and the `h` hold copy. Receiver, in `mt_ghost_set_pose` after set_animation:
  `if (_sample[$ "ah"] == 1) { _par.set_base_hold_on_last_frame(); } else { _par.set_base_loop(); }`
  and when `az == 1` use `_par.base_to_frame(_a, _sample.f)`; in step `_g.par.animate(_g.mt_sample[$ "az"] == 1 ? 0 : _g.par_anim_spd)`. New optional fields: bump MT_PROTO if 30 is considered released.
  Check set_base_loop against one-shot modifiers: it touches base slots only.
- Test: charge the hoe on the guest, sample host ghost's `base_current_frame_index` over 1 s: constant.

## 3. The stop-to-walk hold point uses the receiver's send_interval (bug, high confidence, only with differing configs)
- `mt_players_on_pose`: `var _hs = _s - mt_config().send_interval;` but the pose at `s` holds up to the SENDER's interval of walking (and `h` is decided with the sender's `_since > send_interval*2`).
- Sender 10, receiver 3: up to 10 frames of walking played in 3 (a 3x lurch at every start). Sender 3, receiver 10: the first 3 frames of walking crawl over 10.
- Fix without wire shape change: sender adds `_pose.hi = _cfg.send_interval` beside `h`; receiver `var _hs = _s - (is_numeric(_d[$ "hi"]) ? clamp(_d.hi, 1, 10) : mt_config().send_interval);` (name it e.g. `hn`; `hi` is just a suggestion).
- Test: movement_start_stop with guest `send_interval` 10, host 3: no step > 2x pace.

## 4. Reordered poses are thrown away (improvement, high confidence they are dropped)
- `mt_players_on_pose`: `if (_s <= _peer.last_s ...) return;`. UDP through `companion` is neither ordered nor buffered; with jitter above 50 ms (20 poses/s) late poses arrive routinely, so jitter counts as extra loss, though playback is still 100 ms+ short of them.
- Fix: build the sample struct first, then:
```
if (_s <= _peer.last_s && _peer.last_s - _s < 600) {
    var _g = _peer.inst;
    if (_d[$ "l"] == _peer.loc && _g != undefined && instance_exists(_g) && _s > _g.mt_play) {
        var _i = array_length(_peer.buf) - 1;
        while (_i >= 0 && _peer.buf[_i].s > _s) { _i -= 1; }
        if (_i >= 0 && _peer.buf[_i].s < _s) { array_insert(_peer.buf, _i + 1, _sample); }
    }
    return;     // never touches hidden, loc, moving, last_s
}
```
- Safe: only fills a gap ahead of the playback position, same room. (A late pose older than a synthetic `h` copy is a resend of the same spot.)
- Test: dev counter of inserted poses over `lag_play_together`'s proxy; spike_lag "still"/"jumps" before and after.

## 5. Fixed 7-frame delay is what runs out under jitter and loss (the 8/485 stall) (improvement, medium)
- Tolerance for a gap is delay (7) + MT_EXTRAPOLATE_FRAMES (6) = 13 frames. Jitter 80 ms per hop is ~5 frames (farmhand to farmhand is two hops, ~10), plus 3 per lost pose. Then `play` hits `_newest + 6` and the ghost stands.
- Proposal: grow the delay only when arrivals are uneven; on a clean line behaviour is unchanged.
  In on_pose (in-order poses, after the room/restart reset; reset these fields there and in MtNet's peer struct):
```
var _now = __mt_rt().frame;
var _off = _now - _s;
if ((_peer[$ "off_until"] ?? 0) <= _now) {      // two 5 s windows: follows clock drift
    _peer.off_prev = _peer[$ "off_cur"] ?? _off; _peer.off_cur = _off; _peer.off_until = _now + 300;
}
_peer.off_cur = min(_peer.off_cur, _off);
var _late = _off - min(_peer.off_cur, _peer.off_prev);
_peer.late = max(min(_late, 24), (_peer[$ "late"] ?? 0) - 0.02);   // per pose: ~1 frame/s back
```
  In step: `var _delay = clamp((_peer[$ "late"] ?? 0) + 3, mt_config().smoothing_frames, 30);` (replaces the config read). The controller's -0.3/+0.6 rate limit already makes the change invisible.
  Note a keepalive pose measures lateness too, which is wanted.
- Keep the first-pose/snap code using the same `_delay`.
- Test: spike_lag "wifi"/"bad" rows: `still` should drop; movement_smooth unchanged.

## 6. Walk<->Run (or mount gait) change counts as "standing" for one pose (minor, high confidence)
- `_peer.moving` needs `a` equal to the previous pose's. On a gait change mid-movement it is false: no extrapolation and `_latest` adds elapsed, so a late next pose freezes the ghost.
- Fix: moving = position differs and new `a` is one of Walk, Run, RideWalk, RideRun, Swim (previous may be any). Stopping (Idle/Ride/SwimIdle) stays false, so no overshoot.

## 7. Tool, held item and mount apply ~7+ frames before the pose (bug, medium)
- `mt_players_on_state` applies `ps` at once; poses are played `smoothing_frames` later.
- Effect: the tool vanishes before the swing on screen ends; mount appears under a still-walking character / rider pops off early; `held` appears before the pickup.
- Fix: put `s: _rt.frame` on `ps` (after computing `_state_key`, so it does not count as a change); receiver queues it and `mt_ghost_step` applies entries with `s <= mt_play` (apply at once if no ghost, no `s`, or queue > 8).
- Test: trace ghost attachment and anim per frame during one swing: attachment present on every swing frame.

## 8. Shadow (and coated pet) stay when the player is hidden; shadow stays under swimmers (bug, high for swim/hidden shadow, medium for pet)
- `mt_ghost_draw` returns early when `hidden`, but `shadow_caster` is drawn by SHADOW_GRID and `mt_pet_r` by the renderer, both independent of the draw event. The game itself sets `shadow_caster.animation = undefined` for swim, underwater, whirlpool (AriFsm.gml:1819, :1972, :2055); the ghost never does.
- Steps: farmhand enters a scene, or swims. Host sees a lone shadow on the floor / on the water.
- Fix in `mt_ghost_step`, where the shadow is moved: `var _sa = _g.mt_anim; _g.shadow_caster.animation = (_peer.hidden || _sa == AnimationName.Swim || _sa == AnimationName.SwimIdle) ? undefined : spr_npc_shadow;` (diving/whirlpool unset all animations, so `a` = -1 is ignored by the ghost: send e.g. `ns: 1` if `obj_ari.shadow_caster.animation == undefined` instead, which covers every case). In `mt_ghost_pet_update` treat `hidden` like `!_on`.
- Related, unverified: underwater `a` is -1, so the ghost keeps its last swim frame visible while the player is under.
- Test: dev state reports ghost shadow animation; hide via scene_hides_player, swim.

## 9. Name tag ignores the rider offset (minor, high)
- `mt_ghost_draw`: tag at `_y + _g.z - 44`, rider drawn `_roy` higher (negative): tag overlaps the rider's head. Fix: `_y + _g.z + _roy - 44`.

## Checked and found sound (read only, nothing run)
- Stale/duplicate/restart handling of `s`, room change starting a fresh timeline, ghost re-creation after the game destroys instances, per-peer and per-ghost error containment, animation/cardinal range checks.
- Playback clock: rate bend, +90/-30 snap, advancing a standing player's time between keepalives, stop resends (they also clear `moving` when a sender pauses mid-walk), extrapolation cap, warp detection incl. riders with lost poses, pet interpolation and its warp rule.
- Walk/run frame nudge with wrap-around; cardinal changes keep the frame index.
- Depth of ghost and mount parts (same sub-offsets as described for the game); z applied to draw but not shadow or depth, like the player's own object.
- Name tag draw and HUD (camera override restored on error).
- Not judged: lighting at night (needs eyes); slow-sender pacing (already in TODO.md); pet/bobber drawn at the ghost's depth rather than their own (cosmetic, only the palette-less pet and bobber); bobber moves at 20 steps/s.
