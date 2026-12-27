# Save safety review (branch improve/smooth-multiplayer)

Found by reading only (nothing run). Line numbers are of the working tree.

## S1 (high) A farmhand that leaves mid-day loses items and gold for good

- Where: `mod/mt/gml/MtMenu.gml` `mt_menu_do_disconnect` / `MtFarm.gml` `mt_farm_leave` (no save); the mod never calls `save_game` (only `MtDev.gml:412`).
- Steps: farmhand takes an item from a shared chest (or buys something, separate wallet), then F9 > Leave (or the game's quit to title, a crash, or a dropped line at the overnight summary, where `mt_farm_save_guard` vetoes the save because `adopted` is false). Joins again.
- Effect: the farmhand's save is last night's, so the item is not in the bag. The host's world already has it gone from the chest (saved at the host's night): destroyed. A purchase: the ledger has the lower gold (`gr` on leave), the item is gone. The reverse duplicates: items put in a chest, or sold to a shop, come back in the bag while the chest keeps them / the ledger keeps the gold. Contradicts DESIGN section 6 ("never created or destroyed by synchronization").
- Refutation tried: `farmhand_rejoin` sends `save` before `quit_to_title`, so no scenario covers it. README "Limits" only mentions the host's game closing; the Leave popup gives no warning. TODO "Keep waiting" is about the opposite case.
- Minimal fix: on a deliberate Leave (and before the game's own exit, if hookable) save the farmhand (`ARI.save_position` set, then `save_game(exact_save_path(Game.unique_identifier, false))` while `adopted`), before `mt_menu_set("off")`. Crashes and drops remain; either autosave the farmhand after chest/shop actions or document it.
- Scenario: `farmhand_leave_keeps_bag`: join, host puts item X in a chest, guest takes it, guest uses F9 Leave (no `save` command), rejoins; expect X in the bag.
- Confidence: high for the behaviour; whether to fix or document is a maintainer call.

## S2 (high, narrow) Host tab overwrites a damaged sidecar with an empty host tag: ledger and host key gone

- Where: `MtFarm.gml` `mt_farm_read_tag` (no `.bak` recovery), `MtScreen.gml` `mt_host_setup_for` / `mt_host_write_tag` (~l.530-550).
- Steps: a crash or full disk during a save truncates `mod_data/mistria_together/saves/<ident>.json` (the case MMAPI keeps `<ident>.json.bak` for, and recovers from on load). Player hosts from the title: Multiplayer > Host > farm > Play.
- Effect: `read_tag` returns undefined, so `write_tag` writes a fresh `{role: host}` tag over the damaged file before the game loads. The load then parses fine, so `.bak` is never used; the next save copies the fresh tag over `.bak`. All farmhand balances, wallet mode, mines/rank/password are lost, and a new `hk` is made: every existing farmhand has the old key pinned and is refused for ever ("This is not the player who started this farm").
- Related: the same `read_tag` miss lists a farmhand save with a damaged sidecar as an own farm in the Host tab, and writes a host tag over it (fhid lost).
- Refutation tried: loading via Continue/Load menu does recover (`mmapi_modsave_run_load`); only the title Host path (and Join's `_is_ours` check) bypass it. No scenario damages a sidecar.
- Minimal fix: in `mt_farm_read_tag`, if the file exists but does not parse, read `path + ".bak"`; if neither parses, do not write over it (show an error).
- Scenario: `host_sidecar_damaged`: host with a farmhand in the ledger, save twice, truncate the json, host from the title, expect the ledger and `hk` unchanged.
- Confidence: high.

## S3 (medium) A journal (manual) save while hosting omits items lying in rooms the host is not in

- Where: `MtItems.gml` `mt_items_adopt_grid` (`_lost.clear()`, ~l.762); parked again only in `mt_items_on_new_day` and `mt_items_give_back`; `MtWorld.gml` `mt_world_save_guard` only releases perks.
- Steps: host with a farmhand; eggs in the coop / drops on the farm / season-change crops; host is in the house (the mod has moved them from `lost_items` to its own list within a second). Host saves in the journal, quits without sleeping, loads that save (Continue picks it).
- Effect: those items are in neither `lost_items` nor an instance, so not in the save: gone. Includes items a farmhand dropped elsewhere.
- Refutation tried: `save_game` calls only the save guard and modsave collectors; neither parks. `items_survive_last_leave` and `parked_items_overnight` cover session end and day end, not a mid-day save.
- Minimal fix: host's save guard pushes the untaken entries into their grids' `lost_items` (as `mt_items_park_untaken`) and remembers them, then removes exactly those again on the next tick, before `mt_items_adopt_lost` (or clears meta/live and lets them be adopted anew, re-announcing with removal of the old ids).
- Scenario: `parked_items_manual_save`: host drops on the farm, goes inside, waits for `meta >= 1`, makes a manual-path save (dev `save` variant), quits, loads it; expect exactly one item.
- Confidence: high.

## S4 (medium) Ledger and wallet mode are per farm, not per save file: loading another save of the farm mixes them

- Where: MMAPI sidecar is keyed by game ident only (`mmapi_modsave_prefix`), shared by the autosave and every journal save; `MtFarm.gml` `mt_farm_save_apply` takes mode and ledger from it whatever file is loaded. It is also written before the vault save, so a failed save (full disk) leaves it ahead of the .sav.
- Steps: separate wallets, farmhand has 5000g. Journal save. Later switch to shared (pool = 5100, ledger zeroed), sleep. Load the older journal save.
- Effect: host gold 100 from the old file, mode "shared", ledger 0: the farmhand's 5000g is gone. Opposite order (journal save in shared, switch to separate, load it): the host has the whole pool and the farmhand still has its half: gold created.
- Refutation tried: `wallet_host_tag_fresh` checks only that the tag follows the newest mode. No per-file data anywhere.
- Minimal fix: keep `{wallet, farmhands}` in the tag per save file name (`Game.last_serde_path`, set by both `load_game` and `save_game` before the hooks) and apply the loaded file's entry, falling back to the top-level one.
- Scenario: `wallet_manual_save_reload`: the steps above; expect the sum of all gold to be that of the loaded save.
- Confidence: high for the mix; only reached by loading an older save after a wallet switch (balances alone drifting with an old save is the lesser form).

## S5 (medium-low) Adopting a host-tagged copy destroys its ledger, and the .sav backup cannot be restored

- Where: `MtFarm.gml` `mt_farm_adopt_save` copies only the autosave `.sav`; the farmhand's first save replaces the sidecar.
- Steps: player has a hosted farm X (sidecar role host); a friend hosts a copy of X; player joins > "Use it".
- Effect: sidecar becomes farmhand: that farm's ledger, `hk`, password are lost. Every save of ident X (also untouched journal saves) is now treated as a farmhand save: hidden from the Host tab and sent back to the title when loaded, including a restored `adopted_*` backup.
- Refutation tried: `farmhand_adopt_copy` allows the host-tagged case on purpose but never restores; the popup says only "not marked as a farmhand" and "a backup is kept".
- Minimal fix: copy the sidecar next to the backup (`adopted_..._<name>.tag.json`), and say in the popup when the tag is `role: host` that this is a farm hosted on this computer (or refuse).
- Scenario: extend `farmhand_adopt_copy`: after the host-tagged adoption, expect a backed-up tag with the ledger.
- Confidence: high for the behaviour.

## Checked and found sound

- Farmhand save veto before the host's world is in, and after a dropped session (`mt_sync_reset` clears `adopted`); guest solo save veto; join refused for a solo save.
- First-join backup never overwritten; pruning only touches `adopted_*` names tracked in `index.json`; adoption aborts if the autosave copy is missing afterwards (a truncated copy on a full disk would pass: size is not checked). A manual-only save is adopted without an `adopted_*` copy, but nothing overwrites that file.
- Farm settings, ledger and tag do not leak between farms in one game run (title reset).
- Shipping share `owed` / `pd`: survives a host save before the farmhand's report without paying twice.
- A host's farm after hosting: tag, wallet, ledger persist through solo saves; borrowed night perks are released before any save; a queued wallet switch from Host settings is applied once, and reapplied consistently if quit unsaved.
- Farmhand on another farm: `farm_id` and pinned `hk` checks disconnect.
- Removing the mod: farmhand saves load as ordinary saves; in separate mode the ledger is ignored but each farmhand save keeps its last gold.
- Old versions: a sidecar keeps unknown keys on re-save; missing `hk`/`fhid`/`rank` are filled in.
- Note, not filed: copying a host's saves to another computer without `mod_data` loses the ledger and locks out farmhands that pinned the old `hk`; README only warns about this for farmhand saves.
