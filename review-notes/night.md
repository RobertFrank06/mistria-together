# Review: the shared night

## N1. A farmhand whose day ended on the farm is locked at its summary for ever when the host presses "next day" first

Confidence: high (from code; not run). One assumption to confirm in the rig: `obj_ari` survives the summary's farm pan.

Code:
- Game: `scripts/UI/Anchor/Menus/EodMenu.gml:503` moves the player only `if CURRENT_LOCATION_ID != target.location_id`; the first target is always the farm. So a player who passed out ON THE FARM keeps `obj_ari` for the whole first pan (`pan_frames`, 23-32 s, line ~531) and `mt_in_world()` is true at the summary. (AGENTS.md "during the summary the player object does not exist" holds only when the day ended elsewhere, e.g. in bed. Every night scenario calls `go_home` first.)
- Mod: `MtBoot.gml` runs `mt_world_tick` (so `mt_sync_tick`) while `mt_in_world()`. `mt_sync_try_apply_pending` (MtSync.gml) deliberately lets a pending snapshot apply while `Menu.Eod` is open. After applying it does `mt_night_state().gate_open = false` (MtSync.gml:~832). `_n.held` stays true (only `mt_night_on_new_day` clears it).
- Mod: `MtNight.gml` `mt_night_tick`: `Eod open && !gate_open` -> locks `next_day_button`. Held already true, so no `nr` is sent.

Steps: two players. The farmhand passes out on the farm (2:00 while working, or death/faint there); the host goes to bed (or also faints). Night is announced, both see the summary. The host presses "next day" within about 20 s of it opening; the farmhand is still reading. The host's morning snapshot arrives at the farmhand.

Effect: the snapshot is applied over the open summary (calendar jumps to the new day, morning catch-up runs, room reloads), `gate_open` becomes false and the farmhand's button is locked again. The host's ready set was cleared at its new day and the farmhand never reports again, so the next night can never start either: both sides stuck until the farmhand quits. (If the farmhand was not `held`, it instead reports held for the NEXT night and its button stays locked a whole day.) If it had already pressed the button, its own `new_day` then runs on top of the host's date.

Minimal fix: in `mt_sync_try_apply_pending` do not apply while a guest's summary is open: `if (!mt_is_host() && ANCHOR.get_menu(Menu.Eod) != undefined) { return; }` (and drop `Menu.Eod` from the pause exception list). The snapshot then applies after the guest's own `new_day`/wake-up. Check: a late-released farmhand (`night_return_after_it`) still moves on - it does, its own `new_day` runs and then the pending snapshot applies. Belt and braces: in `mt_night_tick` never re-lock once this summary's night was announced.

Scenario `night_faint_on_farm`: connect (farm setup); guest `tp farm`, host `go_home`; guest `faint`; host `bed sleep`; wait for both `eod_button`; tap only the host's `summary_next` until `cal(host) != c0`; sleep 8; expect guest `eod_locked == false` and `cal(guest) == c0`; tap the guest; both in the same day, then sleep a second night and expect it to run.

## N2. Host's day ends first (faint, death, 2:00, ends-day scene): the whole shipping bin is paid to nobody

Confidence: high (from code; not run).

Code:
- Game: `EodMenu.init` calls `sell_shipping_bin_items()` 240 frames after the summary opens (`EodMenu.gml:~100`); it `drain()`s every shipping bin (`:975`).
- Mod: `MtMoney.gml` `mt_money_filter_gold` cancels that payout (`cancelled = true`, `local_bin = value`). `MtNight.gml:271` `mt_night_host_check` computes `_bin = mt_money_bin_total()` only when the LAST player is ready - by then a waiting host's bins are already empty.

Steps: two players, goods worth X in the bin. The host faints / dies in the mines (any way of being "held"). Wait more than 4 s. The farmhand goes to bed. Night runs.

Effect: `ng` carries `bin = 0` and zero shares; the host's own payout was cancelled; the items are gone. All players lose X (both wallet modes). Also the reverse: anything a farmhand puts in the bin while the host is waiting is counted and paid as shares now, but the host already sold, so it stays in the bin and is paid again next night (duplicated gold).

Not covered: `night_host_faints` has an empty bin; `money_faint_no_early_pay` faints the guest.

Minimal fix, in `mt_night_host_check`: `var _mm = mt_money_state(); var _bin = _mm.cancelled ? _mm.local_bin : mt_money_bin_total();` (`cancelled`/`local_bin` are exactly the host's own held-back sale of this night).

Scenario `money_host_faints_bin` (farm setup): `bin_put 4` on host; `bin_same`; note gold; `go_home`; host `faint`; wait `eod_button`; sleep 6; guest `bed sleep`; `finish_night`; expect gain(host)+gain(guest) == total.

## N3. Host's day ended on the farm: a farmhand that presses "next day" first gets yesterday's world as its "morning"

Confidence: high-medium (from code; same `obj_ari` assumption as N1).

Code: a guest's `game.new_day` sets `want_snapshot` with `requested_frame = -100000` (`mt_sync_on_new_day`), so `wreq` goes out at once. The host's `wreq` handler and `mt_sync_tick` have no night check; the host runs `mt_sync_tick` while `mt_in_world()`, which is true at its summary when its day ended on the farm (`EodMenu.gml:503`, see N1). `night_guest_acts_early` (V15) has the host in bed, where the request just stays queued until `send_all` replaces it.

Steps: both pass out on the farm at 2:00 (or host faints on the farm, farmhand sleeps). Farmhand presses "next day" first, host reads on.

Effect: the host sends a snapshot dated yesterday; the farmhand applies it after waking: its calendar goes back, `_n.morning` is cleared (`applied` grew), no waiting popup, "A new day begins"; it plays in yesterday's world while the host drops every change (`gate_open`, MtSync `mt_sync_host_receive`) - seeds, chest moves etc. are lost/duplicated. When the real morning arrives `get_days` grows again and `mt_sync_catch_up_morning` re-runs the daily player steps (inbox, market, festival) already done by its own `new_day`.

Minimal fix: host, `mt_sync_tick`: do not pop `send_to` while `mt_night_state().gate_open` (the request stays queued; `send_all` after `new_day` clears it). `mt_night_on_new_day` clears `gate_open` before `mt_sync_on_new_day`, so the morning send is unaffected.

Scenario `night_guest_wakes_first_host_on_farm`: host `tp farm`, `faint`; guest `bed sleep`; once both have `eod_button`, tap only the guest; wait 10 s; expect guest `night.morning` still true and `cal(guest) == c0 + 1` day (not back to c0).

## N4. Host held at its summary, the others leave before the night is announced: the host's shipping bin is lost

Confidence: high (from code; not run).

Code: the host's sale is held back at its summary (`mt_money_filter_gold`: `cancelled = true`, `local_bin`). When the others leave, `mt_night_on_leave` resets the night and unlocks; nobody announced, so `_m.plan` is undefined. At `new_day`, `mt_money_pay_share` (MtMoney.gml ~243) takes `_share = 0` ("the items stay in the host's bin") - true for a guest, false for the host, whose game has already drained the bin and whose payout was cancelled. Nothing clears `cancelled` on leave.

Steps: two players, goods in the bin. Host faints / dies / passes out first; after its summary is up the farmhand quits for the night instead of going to bed (or the host's relay connection drops). Host presses "next day".

Effect: host gets 0g for the whole bin; items gone. Both wallet modes. The toast says "your share 0g".

Minimal fix: remember `cancelled_host = mt_is_host()` where the payout is cancelled; in `mt_money_pay_share`, if `plan == undefined && cancelled_host`, pay `_share = local_bin`. Keep `paid_day` unchanged for such unplanned payments (it would become -2 and block the next one).

Scenario `money_host_held_guest_leaves`: `bin_put 4`; host `faint`; wait `eod_button`, sleep 6; guest `session_off`; host `summary_next` until new day; expect host gain == total.

## Checked and found sound

- Ready set: host alone, leaving while in bed or held (with others still online), get-up crossing the announcement (`night_ends_day_once`), 2:00 with everyone at once, a join while the host waits (`night_join_at_summary`), no second announcement while `gate_open`.
- Reconnect at the summary: announcement sent again (X39), late release by calendar day, share handed to the new player number.
- Shares: split in both wallet modes, `owed` in the ledger for a farmhand that quits or comes back (`night_leave_keeps_share`, `night_rejoin_keeps_share`), wallet switch at night (X30), never paid twice for one announced night. All of this assumes the bin total is right (see N2, N4).
- Save guard (a farmhand saves only an adopted world), morning popup around a waking scene, catch-up after skipped days, town rank and night perks around the host's new day.
- Note: TODO's "Both drop at the summary" second announcement has an empty bin for the same reason as N2; the N2 fix covers that part.

Not checked in depth: festivals beyond the existing scenarios, the `ng` crossing a join by one network delay (a just-joined game not counted by the host might receive the announcement and end its day; very narrow, not confirmed), children/pet morning events.
