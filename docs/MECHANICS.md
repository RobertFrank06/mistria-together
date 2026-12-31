# Fields of Mistria mechanics in multiplayer

Every system of the game, what should happen when two or more people play one
farm, what the mod does, and the proof. Written 2026-12-09 for 1.6.2, updated
2026-12-28 for 1.7.1 (story, mines, money and animals shared).

How this was made, so you know how far to trust it:

- **The game's own scripts** (game v1.0.8, `assets.bak.zip`): the 47 menus
  the game opens (`Menu.*`), every step of `new_day()`, the save sections,
  `fiddle/requirements.toml`, `world_mod.toml`, `cutscenes.toml`,
  `letters.toml`, `quests/request_board.toml`, `stores.toml`,
  `festivals.toml`, `dates.toml`, `children.toml`, `spouse.toml`, and the
  systems in `scripts/GameplaySystems/` (`SaturdayMarket.gml`, `Stores.gml`,
  `NpcFarming.gml`, `Archaeology.gml`).
- **The wiki** (fieldsofmistria.wiki.gg, pages Day Cycle, Seasons, Mines,
  Ranching, Town Rank, Marriage, Friendship, Calendar Events, Saturday Market,
  Weather, Magic Spells, Quests, Carpenter, Museum, Fishing, Spring
  Festival, Shooting Star Festival, Harvest Festival, Animal Festival,
  Version History, Category:Store, Mill, Hayden's Shop (Adoption), Animal
  Sprite Statue, Animal Feed, Manor House, Monsters, Achievements, Bathhouse,
  Wishing Well, Bell Tower, Infusion, Message in a Bottle, Automation, and
  the whole page index Special:AllPages A to Z, checked 2026-12-10). Fields of
  Mistria has no official multiplayer, so the multiplayer rule below is
  Stardew Valley's co-op unless `DESIGN.md` says otherwise.
- **The 1.0 patch notes** (fieldsofmistria.com, PC Gamer, wiki Version
  History; checked again 2026-12-10): renown cap 100, the Town Repair
  questline, the Mistril town rank event, heart level 10, marriage and
  children, festival setup days not weddings (1.0.3). Each has a row below;
  nothing newer than 1.0.8 was found then (1.0.9 came on 2026-12-18; the scenarios run on it).
- **The test rig**: scenario names in the Proof column run real games against
  each other (`tools/gametest.py run <name>`).
- **Little play by hand.** Two players' first day and half of the second were played step by
  step on 2026-12-28 (farming, chest, bed, night, leaving and rejoining, a mine fight); nobody
  has played a full in-game week yet. The scenarios drive the game through test
  commands, not the way a person plays. Lines marked "untested" are reasoning from the
  scripts, not seen in a game.

Status: **OK** tested and works. **Untested** the mod handles it, no scenario
proves it. **Gap** does not work as a player would expect, or probably does
not. **Personal** each player has their own, on purpose (as in Stardew).

## At a glance (2026-12-28, 1.7.1)

About 125 rows tested and working (OK), about 35 personal on purpose, the rest
tables that explain or things with nothing to share. What is still wrong is in
[TODO.md](../TODO.md).

How this list was checked (2026-12-11, game v1.0.8), so it need not be
redone: every `fiddle/` data file; every requirement kind; every location,
world mod, building, furniture behaviour, item use kind (`ItemUse`),
special-cased object (`ObjectId` in the scripts), player state
(`PlayerState`), menu (`Menu.*`), save section, setting and spell; the
`GameplaySystems` folders; the scene scripts (`mist_scripts/`) for world
changes; the runtime facts (`T2R.write`); the wiki's feature list and the
1.0 patch notes; the Stardew, Terraria and Minecraft claims (fact-checked
from web sources). A new game patch needs the same sweep for what it adds.

Every data file in the game's `fiddle/` folder (v1.0.8) was checked against
this list; the ones without a row hold nothing that differs in multiplayer
(controller rumble, tile rules, lights, footsteps, camera, fonts, UI).

## The big picture

The host's save is the world: the farm, the town's state, buildings, animals,
chests, calendar, weather, museum, and by default the gold and the town rank.
The story and the quests of the story, the town and the request board have one
progress for everyone. Each farmhand keeps a character: bag, skills,
relationships, heart quests, mail. This is close to Stardew Valley's co-op.

Played alone, the game keeps its own rules: the mod changes no prices, damage,
drops or growth. What differs while playing together is what co-op needs: menus
do not stop the clock, nothing skips time, the day ends for all at once, and a
few things are the host's to do (Buildings and the house).

One thing differs from Stardew and matters most: in Mistria a lot of what
you can *do* is unlocked by **story scenes you have seen yourself**
(`seen_cutscene` requirements), and a farmhand may join **a farm whose
story it was not there for**. Since 1.7 a newcomer takes over the farm's scenes
and quests, and story scenes play for everyone (`DESIGN.md` section 3). Heart
events stay each player's own.

## Unlock conditions

Shops, letters, quests, scenes and world changes are gated by requirements
in the game's data. Counted over all of `fiddle/` (2026-12-11); whether a
farmhand passes one depends on where the game reads it.

| Requirement (times used) | Read from | For a farmhand |
| --- | --- | --- |
| `repaired_*` (carpenter 47, inn 34, general store 26, Hayden's farm 6), `unlocked_deep_woods` (18), `unlocked_summit` (2), `broke_fire_seal` (3) | world unlocks | the host's, sent with `wu`: passes when the host's does |
| `reached_mines_level` (51) | deepest floor | shared (`md`) |
| `donated_item` (3) | museum | shared |
| `reached_renown_level` (17) | town rank | shared by default |
| `opened_mines` (5), `seen_cutscene` (6) | the player's scene history | the unlock-only scenes come from the host (`wu` field `sc`) with the story's |
| `has_upper_floor` (3), `has_any_animal` (6) | the farmhouse, the animals | the host's world |
| `world_fact_is` (30) | T2R world facts | in the data these are all the player's own: each townsperson's relationship status (best friend, dating, fiance) and one tutorial fact (`jo_explained_animal_festival`). Personal, so a farmhand's dating letters and scenes follow the farmhand's own relationships, which is right |
| `is_season`, `reached_date`, `day`, `year`, `is_day_type`, `days_after` (~380) | calendar | shared |
| `has_item` (244), `acquired_item` (20), `has_gold` (6) | the player's bag, history, gold | personal |
| `completed_quest` (108), `reached_heart_level` (74), `met_npc` (3) | quests, friendship | story, town and request-board quests count for everyone (`qs`); heart quests and friendship are personal |
| `reached_skill_level` (35), `has_perk` (6) | skills | personal |
| `shipped_item` (43), `shipped_tag` (14) | what the player has shipped | every game sells the shared bin, so everything in it counts as shipped for every player online at night, whoever put it in. Generous; kept, since the bin is shared (not checked against Stardew) |
| `is_player_birthday` (36), `unlocked_animal` (24) | the player | personal |

## Locations

The game has 89 locations (`fiddle/locations.toml`). Every one is part of
the host's world and shared: changes in it are sent live and the morning
snapshot carries it (`mt_sync_grid_shared`). The one exception is the mine
floors (`dungeon`), shared unless the farm has `mines_own` (see Mines).

| Group | Locations | Rule |
| --- | --- | --- |
| The farm and its buildings | farm, coops, barns, greenhouses (`small_coop` ... `large_greenhouse`) | shared, the host's (Farm, Buildings) |
| The farmhouse | `player_home` and its rooms (west, east, north, upper floor) | the host's house, everyone lives in it (DESIGN section 2) |
| Town and the wilds | town, beach, eastern road, deep woods, narrows, summit, western ruins, Hayden's farm, Dragonsworn glade, Aldaria | shared; townsfolk follow the host's schedules (`vs`, `va`) |
| Shops and homes of townsfolk | inn and rooms, blacksmith, general store, manor house rooms, Seridia's and Caldarus' houses, museum and its wings, mill, bathhouse | shared rooms; what happens inside (shops, the museum) follows its own row |
| Secret rooms | `narrows_secret`, `beach_secret` | shared rooms, the entry a world unlock; their chests are each player's own (Smaller systems) |
| Story places | the five seals, Seridia's chamber, priestess quarters, the abandoned mines and pit | shared rooms; what happens there is story, played together (`st`) |
| Mines | `mines_entry` (shared), `dungeon` floors | shared floors, by default |

## Playing together

What the mod itself adds, with no counterpart in solo play.

| Mechanic | Multiplayer rule | Mod | Status, proof |
| --- | --- | --- | --- |
| Joining | a farmhand joins from the title screen; LAN list or address; optional password | a farmhand save made for that farm, then the host's world snapshot | OK `farmhand_first_join`, `join_snapshot`, `join_tab_lan`, `join_locked_prompt`, `menu_lan_join`, `farmhand_held_until_snapshot`; also `host_first_time_kept`, `host_from_title`, `join_tab_refresh` |
| Character between sessions | the character belongs to the farm it was made for | the same farmhand comes back; a solo save cannot join; a farmhand save cannot be played alone | OK `farmhand_rejoin`, `farmhand_solo_refused`, `farmhand_offline_refused`, `farm_state_stays_with_farm`; also `farmhand_adopt_copy` (the save and its tag are backed up), `farmhand_rejoin_after_title_wait`, `farmhand_title_resets_join`, `farm_host_key_pinned` |
| Rejoining after the host played days alone | the farmhand's save is from an earlier day | the joiner's date is set from the host's snapshot (`MtSync.gml:483`, `mt_sync_on_host_day`); no new day runs in the farmhand's game for the skipped days, so the per-player morning steps of those days do not happen for them: letters dated in that gap, quests that start on a date, the festival quest of today, and the daily flags cleared in `ARI.on_new_day` (once-a-day objects, `used_object_today`) stay as the save left them until the next night | OK, partly: when the snapshot moves a game to a later day, `mt_sync_catch_up_morning` runs the player's half of the morning once: the daily flags, `festival_new_day` (today's festival quest) and `ARI.inbox.on_new_day` (letters whose requirements pass now). Tested `festival_rejoin_late`, `rejoin_new_year` (once-a-year shop items, a festival that is over), `rejoin_daily_flags`, `rejoin_mail`. Birthday letters of skipped days are made up (the catch-up runs the mailbox for each skipped day, up to 28; `rejoin_birthday_mail`). Quests that start on a date: from the game's code (checked 2026-12-13) the only calendar-started quest is a festival's (`Festivals.gml:355`, `festival_new_day`), which the catch-up runs for today; a festival of a skipped day is over, so its quest has nothing to start. Every other quest starts from a scene, a letter or the board, which the mod syncs or catches up. Not checked against the quest data files (they were not at hand), so a date field there would reopen this |
| Joining late (during the night, at the summary) | at the host's summary the newcomer gets the farm at once and plays on; once the night has begun it gets the morning, and is not counted for tonight | yes | OK `night_join_during`, `night_join_at_summary` |
| Leaving, dropped connection | the others play on; a ready player who leaves does not block the night | yes; an open chest is closed, gold spent offline stays spent; the farm cannot be used until the farmhand is back (chests, tools, planting, placing, items on the ground), a bed can; a full session keeps the place for a minute | OK `same_game_new_number`, `bag_never_placed`, `mine_floor_reconnect`, `night_disconnect`, `night_drop_three_players`, `chest_closed_on_drop`, `money_offline_spend`, `lag_silent_outage`, `reconnect`, `farm_held_while_cut_off`, `lag_silent_outage`, `lag_slow_join`, `items_held_while_cut_off`, `offline_notice_closes` |
| The host quits | the session ends; nothing of a farmhand's day is saved | "Connection lost: <host> closed the farm" with one button, "Main menu"; it closes by itself if the host is back first. After a dropped connection the farmhand can also keep waiting | OK `host_closes_farm`, `host_gone_notice`, `join_never_arrives` |
| Saving | the host's save is the world; each farmhand's own save holds the character, and the host's save a copy of its bag | at the night and when leaving, after the host's world is in; the bedside diary saves the same way | OK `farmhand_no_early_save`, `farmhand_diary_save`, `chest_broken_while_open` (the menu closes), `chest_open_crash`, `farmhand_leave_keeps_bag` (also when leaving right after picking something up), `bag_with_the_farm` (a crash, and a host that quit without sleeping: nothing lost, nothing doubled), `wallet_conservation` |
| Seeing each other | others drawn with look, tools, held item, name; no player limit (`spike_ten_players`, by name) | a player in a scene is hidden | OK `movement_smooth`, `movement_start_stop`, `scene_hides_player`, `peer_faults`, `tool_with_swing`, `real_actions` (every tool, both ways; fishing only with `ghost_after_cast`) |
| What others see a player doing (`PlayerState`: walking, swimming, diving and resurfacing, jumping, fishing, tools, sword, spells, kissing, being hurt or knocked back, riding) | all three draw every player's actions | the pose (`p`) carries the player's own animation, frame, height and room, so every state is drawn as the game animates it; a rider is drawn on the mount; a player in a scene is hidden | Walking OK `movement_smooth`. Looked at with the playtest tools (2026-12-12, the farmhand acting, the host watching): jumping, sword swings, swimming and being hurt are drawn as the farmhand sees them. On the same spot each sees their own character in front OK `same_spot`. Fire Breath's glow and puffs are drawn on the caster's copy OK `fire_glow_seen`; the cast bobber is drawn since 2026-12-13 (`bx` `by` `bs` `bi` in the pose; looked at, no scenario) |
| Hurting or bumping into each other | Terraria: PvP off by default, a toggle; Minecraft: PvP a server setting; Stardew: none | others are drawn only (`obj_mt_player`, no hit box or collision): tools, bombs (`CombatTarget.Enemy`) and spells never touch another player, and players walk through each other. Kept: a cozy game, like Stardew, no PvP option | OK by design (from the code) |
| Giving items | throw it (the game's Throw key), or put it in a chest (no trade window) | thrown and dropped items are picked up once; a throw into a chest or the bin counts there | OK `thrown_to_friend`, `items_pickup_once`, `items_taken_gone_for_host`, `items_kept_between_guests`, `items_taken_while_away`, `items_bag_full`, `chest_lock`; also `items_survive_last_leave`, `chest_open_before_join`, `chest_fresh_on_grant`, `chest_on_table`, `table_chest_watched`, `chest_handover_no_resend` |
| Poor connection | play holds, changes arrive late but arrive | movement falls back to TCP | OK `bad_network` |
| Two players marrying the same townsperson | Stardew: one player per villager (who wins a race is not documented) | each game sends its fiances and spouses (`ms`); the romance choice with a townsperson another online player is engaged or married to is locked (`dialogue.romance_prompt_guard`). The host remembers the fiances of a player who left (`ms` field `o`) and keeps them locked for everyone while that player is offline | OK `marry_same_townsperson` (after the host proposes to Juniper the farmhand's romance choice with her is locked, the host's stays open), `marry_offline_player` (the farmhand proposes and leaves: the host's choice stays locked). Gap: the memory lasts only as long as the host's game runs, and a proposal made before a player first joined is not known |
| Different versions | Stardew, Terraria and Minecraft all refuse a player on another game version | a different Mistria Together version is refused ("mod version mismatch", `MT_PROTO` in the hub). The game's own version (Fields of Mistria 1.0.8 vs a later patch) is compared in `hi`: item and object ids, scripts and save fields can differ between patches, and the mod sends objects as the game's own save data | OK `game_version_refused`: `hi` carries the game version (`gv`) and the MOMI mod list (`mods`); a farmhand whose game version differs from the host's leaves with a notice; a host only toasts about a guest on another version; a different mod list only toasts |
| Other mods installed | tModLoader downloads the server's mods on join and refuses mismatched versions; SMAPI has no built-in check (a community mod adds one) | not compared: a content mod that adds items or objects on one side only can send ids the other game does not know | OK `mod_item_unknown` (an item id the receiver lacks loads as `unknown_item`, but each game keeps the original entry per object and slot and sends it back with its original id, so the player with the mod keeps the item), and `hi` lists each player's MOMI mods with a toast on a difference |
| Different game languages | all three: each player sees their own language | the game's state is sent as ids, so each game shows items, townsfolk and places in its own language. The mod's own screens and messages (Multiplayer menu, "could not finish the building" reasons) are English only | OK for the game; the mod's text is English only (Known) |
| Bug report | the logs of the last ten games are kept as ZIPs in the helper's `logs` folder; `mistria-together logs` makes one now | a ZIP with logs and versions | OK `tests/report.rs`, `tests/steam_sessions.rs` |

### Co-op features the reference games have

Checked 2026-12-11 (Stardew from guides and wiki snippets; Terraria and
Minecraft from their wikis). "Decision" is the proposed rule for this mod.

| Feature | Stardew | Terraria | Minecraft | This mod today | Decision |
| --- | --- | --- | --- | --- | --- |
| Text chat | yes (T), `/emote` | yes, `/me`, team chat | yes, `/me`, `/msg` | yes | OK `chat_line`: a line typed in the Multiplayer panel (**Say something**) reaches everyone as a toast (nearly the only one, `quiet_screen`); the panel keeps the last five |
| Emotes | yes | yes (per-emote commands) | none built in | none; Mistria has no player emotes to send | Not planned |
| Other players on the map | | | names in the world and the Tab list | name tags in the world, and a head with the name on the game's map (`MtMap.gml`): in houses at the house, in the mines at their entrance, in coops, barns and secret rooms where the player went in | OK `map_players` |
| Who is online, ping | the Social tab lists online players | `/playing` | `/list`, Tab | the panel: names and ping | OK as it is |
| Kick, ban | host: `/kick`, `/ban` | server console | operators | the host picks a player under **Players** in the panel: out for now, or banned until taken back (`ko`); a ban goes by farmhand and by helper id (`hi` field `pid`) and is saved with the farm | Built 2026-12-31, not run in the game yet: `player_kick_ban` |
| Inviting friends | Steam/GOG invites, invite code | Steam invites, IP | LAN list, IP, Realms | Steam friends with an open farm, invitations (offline friends too), "invited only" farms and "Join Game" (`steam_menu` and `tests/steam_sessions.rs`, with a stand-in for Steam); local list; saved servers | Inviting from the game works between real accounts; a farm listed without an invitation and "Join Game" are still to be confirmed (TODO) |
| The host leaves | the farm closes for farmhands | the session ends | LAN world closes; servers stay | the session ends, the farmhand is told the farm is closed (`host_closes_farm`) | OK, as Stardew |
| Playing while the host is offline | no | no (Host & Play) | only on servers | no: a farmhand save cannot load alone | OK, as Stardew (DESIGN: the host's save is the world) |
| Dedicated server | community only | yes | yes | none; the optional relay only passes traffic, the world runs in the host's game | OK; a world server would need the game itself, out of scope |
| Who is ready to sleep | all must sleep; a count of players ready is shown | | all (or a set share) must sleep | all must, or most if the host chose that (with two players both); the ready list shows while someone waits | OK `night_most_in_bed` |
| Giving items to a player | drop or chest | drop or chest | drop or chest (no trade) | drop or chest | OK, as all three |

### The game's own settings

Each game reads its own settings file. Most are looks, sound and controls
(personal, nothing to decide). The ones that change play:

| Setting | What it does | Multiplayer rule | Mod | Status |
| --- | --- | --- | --- | --- |
| Day length (`day_time_speed`) | minutes per in-game day | one for the session | the host's | OK `clock_day_length`, `clock_day_length_restored` |
| Pause when unfocused (`pause_on_unfocus`) | stops the game in the background | must not stop a session | the game keeps running while in a session (README) | OK |
| Oversleep penalty (`oversleep_penalty`) | passing out wakes you at 10:00 | each player's own: it only moves that player's waking | the morning jump does not move the session clock (time skips) | Personal (from the scripts, `AriUtils.gml:109`) |
| Fire burns fruit trees (`can_burn_fruit_trees`) | a fire spell may burn fruit trees (`Chop.gml:60`) | the farm's trees are shared, so it is the host's setting | the host sends its setting in `tm` (`fb`); a farmhand's game takes it while in the session (its own value is put back when it leaves) | OK `fire_fruit_tree_setting` (host off: the farmhand's fire, even with their own setting on, leaves the tree on both farms; host on: it burns on both) |

## Day and time

| Mechanic | Solo | Multiplayer rule | Mod | Status, proof |
| --- | --- | --- | --- | --- |
| Clock | 6:00 to 2:00, about 12.5 min a day (longer in settings) | one session clock; menus do not stop it | host's clock, others follow; host's day length | OK `clock_guest_menu`, `clock_host_menu`, `clock_day_length` |
| Pause | menus pause | nothing pauses everyone, but time stands still while every player has a menu open | yes (`tm` field `hs`); a player waiting at the summary does not count | OK `clock_solo_unchanged` (alone, a menu pauses as in solo). Built 2026-12-31, not run in the game yet: `clock_all_menus` |
| Time skips | timed recipes, scene time jumps, oversleeping jump the clock | a recipe with a duration moves the shared clock for everyone, midnight at the latest; the other skips do not | yes (`tj`) | OK `scene_clock_runs`. Built 2026-12-31, not run in the game yet: `clock_craft_time`, `clock_no_skip` |
| Going to bed | ends the day | everyone must be in bed, or most if the host chose that | "ready" list, night starts when all are, or 20 s after most are | OK `night_both_sleep`, `night_one_waits`, `night_most_in_bed`, `bed_connection_lost` (up again), `night_host_first_sprinkler` (the host's day ended early: planted and fed after that still counts); also `night_guest_acts_early`, `night_guest_cannot_advance` |
| Which bed (`ARI.last_bed_used`) | the player wakes at the bed they last slept in | Stardew: each farmhand has a bed in their own cabin; Minecraft: each player's own spawn bed | any bed in the shared world counts; each player wakes at the bed they chose (`mt_night_go_bed`); two players may pick the same bed and wake on top of each other. Fine: Mistria has no cabins, and DESIGN section 2 has everyone in the host's house | OK by the night tests, all of which put both players in the same bed (the dev `bed` command lies down in the house's first bed); that they are drawn on top of each other in the morning is cosmetic |
| Lying in bed | in the sleep scene only | seen by everyone | going to bed lies the character down in it, two players beside each other; getting up puts them back where they stood. They fall asleep lying there (scene `mt_sleep`); with a spouse from the town the game's own scene plays | OK `bed_shared` (also: the last one in bed gets no waiting window) |
| Passing out at 2:00, dying in the mines | wake at 10:00 with 75 % | the same, for each player | yes | OK `night_two_am`, `night_faint_holds`, `night_host_faints`, `night_faint_on_farm`, `night_guest_first_host_on_farm`, `night_ends_day_once`, `night_return_after_it`; also `clock_two_am` |
| Overnight summary, shipping payout | summary screen, bin sold | each player sees their own; with separate wallets the bin pays whoever put the item in | yes | OK `night_drop_at_summary`; a farmhand that quits at the summary still gets its share: `night_leave_keeps_share`, `night_rejoin_keeps_share`; one whose game ran the night alone after a drop does not keep a second copy of the bin: `money_night_offline`; a host whose own server goes away at the summary is paid the whole bin (`drop_at_the_wrong_moment`) |
| Renown level-up at night | reward popup in the summary | each player's own | yes | OK `night_renown_level_up` |
| New day: crops grow, wither at season end, forage, dig sites, weather | `new_day()` | the host's world for all | host runs it, farmhands adopt the snapshot | OK `host_new_day`, `join_snapshot`, `morning_one_snapshot` |
| Weather and forecast | daily, rain waters crops | shared | yes; a rain spell is copied without watering twice | OK `rain_spell_local`, `rain_spell_farmhand` |
| Seasons, new year | day 28 ends a season; ripe crops of the old season are picked by the game and go into the Lost and Found box (without it they stay on the ground), the rest become wilted plants (`Grid.gml:880`) | shared, the crops go into the host's box | follows the calendar | OK `season_crops_once`, `season_change` (spring to summer), `new_year` (Winter 28 to Spring 1 of year two, same world) |

## Farm

| Mechanic | Solo | Multiplayer rule | Mod | Status, proof |
| --- | --- | --- | --- | --- |
| Tilling, watering, planting, harvesting | grid changes | shared live | changes go through the host | OK `live_changes`, `live_conflict`, `hit_seen_fast` (in about 60 ms); also `away_and_back`, `live_change_next_to_remote`, `live_during_snapshot`, `soil_same_spot` (both at one spot), `changed_then_left` (done far from the player, who leaves at once), `grass_on_dug_ground` |
| Water sprite statues (sprinklers) | essence stone in; waters soil around it at day end, one charge a day | shared | a farm object: the charge syncs like its contents; the host's day end waters, the morning snapshot carries growth and charge | OK `sprinkler_shared` (the farmhand's stone, one charge used, a watered turnip grows on both, one out of reach does not) |
| Two players on one crop at once | - | one wins | the host's order wins; both may get the item | Known, accepted (HELP) |
| Trees, stumps, rocks, bushes, grass, breakables (`Data/Grid`; cutting grass drops feed as loose items, which sync as dropped items) | grid objects | shared | yes | OK `live_changes`, `fell_at_once` (a sapling chopped by one is gone for the other; the same tree felled by both gives its wood once) |
| Clod Bombs (a monster drop; thrown, break rocks, trees and objects within 32 px) | the explosion hits grid objects as a tool does | shared | the broken objects sync as changes | OK `bomb_shared` (the farmhand's bomb breaks a rock on the farm; it is gone for the host) |
| Placing objects, fences, machines | grid objects | shared | yes, retried when someone stands on the spot | OK `live_place_refused` |
| Changes in a room the other player is not in; house upgrades | | shared live | a change names its room and is made there at once, whoever is in it; a house upgrade is told to everyone at once (`hu`) | OK for chests `chest_change_far_room`; other objects and the upgrade from the code |
| Chests | storage | shared, one player at a time | chest lock | OK `chest_lock`, `chest_put_while_broken`, `chest_change_far_room`, `chest_farmhand_built` (the shipping box too); things on a table are drawn for the others at once, `chest_on_table`; also `chest_answer_late`, `chest_update_no_drop`, `coop_twin_chest`, `storage_not_stale` |
| Shipping bin | sold overnight | shared bin; separate wallets: whoever put it in is paid, also a farmhand who is away; shared wallet: into the one pot | the host counts who put what in (`mt_money_bin_changed`), kept with the farm | OK `money_empty_bin`. Built 2026-12-31, not run in the game yet: `money_bin_split`, `money_bin_absent` |
| Machines (apiary, terrarium: `factory` objects) | fill, wait, it asks for an item, giving it drops a reward | shared, whoever gives gets the reward | contents and request sync as farm objects; the reward is a loose item | OK `apiary_shared`, `feeder_one_at_a_time` (contents both ways), `factory_collect_farmhand` (the farmhand gives: the request clears for the host, one reward for both) |
| Seed maker | a crop in, 1 to 3 seeds drop at once | shared object, the seeds are loose items | nothing kept in the object; the seeds sync as dropped items | OK by the item scenarios (`items_drop_visible`, `items_pickup_once`, `items_taken_gone_for_host`) |
| Dropped items | on the ground: dropped, thrown, shaken out of a tree, dug up, crafted, furniture taken up | one player picks up | host decides; what appears at a player's own feet (a catch, what did not fit in the bag) is theirs for 3 s first | OK `thrown_to_friend`, `feet_then_left` (left behind before the 3 s are over: for everyone), `items_pickup_once`, `items_taken_gone_for_host`, `items_no_duplicate`; also `items_bad_announce`, `items_gone_after_night`, `items_host_away`, `items_leave_return`, `scene_items_survive` |
| Items the game moves aside itself when a player leaves a room | the game stores them in `lost_items` and restores them untagged on return | one copy | the mod destroys the untagged copy that sits within 32 px of a tagged one of the same kind (`mt_items_drop_untagged_twins`) | OK `items_leave_return` (the host's and a farmhand's drop; the farmhand's case failed with a 4 px limit and was fixed 2026-12-13) |
| Items the game leaves in an empty room (`lost_items`: animal products, pet gifts, quest rewards at home, things that break with nobody there, ripe crops picked at a season change) | kept per room, appear when you enter | shared | the host turns its shared rooms' `lost_items` into tracked items (`id`), so whoever enters first finds them; untaken ones go back at day end | OK `animal_products`, `parked_items_overnight` |
| Rugs, paths | own layer | shared | yes | OK `live_rugs` |
| Farm expansion | Carpenter, 40,000t | host's | `farm_expanded` in the snapshot; a farmhand blocks the entry again on the snapshot's farm while it is not bought | OK `farm_expansion` (blocked like the host before; open the morning after the host buys it). Anyone can buy it (`hu`). Built 2026-12-31, not run in the game yet: `house_upgrade_farmhand` |

## Buildings and the house

| Mechanic | Solo | Multiplayer rule | Mod | Status, proof |
| --- | --- | --- | --- | --- |
| Coops, barns (small to gold), greenhouses, the Mini Museum, large chests (11 buildings in `building.toml`) | blueprint, fill the box, Build | shared; Stardew lets anyone build | only the host finishes; a farmhand's Build asks the host | OK `building_guest_build`, `building_guest_build_host_away`, `building_guest_build_refused` |
| Removing, renaming a building (removing gives the blueprint back, which is how a building is moved; Stardew lets farmhands move buildings when the host allows it) | | host | host only, the farmhand is told; not while somebody is inside | OK `building_host_remove`, `building_sign_guest` |
| House upgrades (4 tiers) | Carpenter | Stardew: each farmhand has a cabin | everyone lives in the host's house, with the host's upgrades; anyone can buy one: the host carries it out, or the buyer gets the price back (`hu`) | Built 2026-12-31, not run in the game yet: `house_upgrade_farmhand` |
| Wallpaper, flooring | the item changes the room | Stardew: anyone | shared, anyone (`de`) | OK `decor_shared`, `decor_at_once` |
| Upper floors | | shared | yes | OK `sync_upper_floor` |

## Animals

| Mechanic | Solo | Multiplayer rule | Mod | Status, proof |
| --- | --- | --- | --- | --- |
| Petting, feeding, hearts | daily care | shared | care state and heart points shared | OK `animals_care`, `animals_pet_same_moment`, `animals_rejoin_hearts`, `animals_while_world_waits` |
| Feed in the troughs | players fill them, the night (and coming home) feeds from them | shared | what a farmhand puts in goes to the host's trough at once (`tf`), whose night feeds from it; feed without a place left comes back | OK `trough_shared` |
| Name and clothes of an animal | the animal menu | shared, by anyone | `nm` and `co` of `an` | OK `animal_name_dress` |
| Letting animals out (coop door, Big Bell) | animals walk onto the farm; outside gives hearts (fewer in rain); one left outside at night loses hearts | shared | in or out is sent in `an` (`o`) when it changes and applied as the Big Bell does; the hearts for being outside count once a day, whoever saw it (`go`); the host's night decides the penalty | OK `animals_outside_shared`, `animal_outdoor_hearts`, `animal_carried_out` (the host lets the chicken out, the farmhand sees it out; the farmhand brings it in, the host has it in). Found by the wiki pass: failed before the fix |
| Products (eggs, milk, wool) | laid overnight onto the floor of the coop or barn (`grid.lost_items`) | whoever collects | the host tracks the floor list as shared items; the farmhand finds them on entering, one pickup each, kept overnight | OK `animal_products` (the farmhand alone in the coop takes the egg, the host finds it gone), `parked_items_overnight` |
| Adopting, selling | Hayden | Stardew: anyone | shared, anyone (`aa`, `ar`); an animal without room is paid back (`ax`) | OK `animal_sold_menu_open`, `animal_trade_guest`, `animal_sold_twice` |
| Animal Sprite Statue (large coop and barn) | essence in; every animal there counts as petted each morning, one charge a day | shared | the statue is an object on its base's child grid; its charge syncs like the sprinkler's | OK `animal_statue_shared` (the farmhand's statue reaches the host; one charge used, the chicken petted on both) |
| Ocarina Sprite Statue (from the Narrows secret chest) | a player plays it: every animal in that building counts as petted; once a day (`activated_today`, `Ocarina.gml`) | shared | the petting reaches the others in `an` (`pat`); the statue's used flag (`activated_today`, cleared at day end) is a runtime field, so each game has its own and another player can play it again the same day, which only pets animals already petted | OK: it is the same object as the Animal Sprite Statue above (`ItemId.OcarinaSpriteStatue`, placed on `ocarina_sprite_statue_base`; essence in activates it, `Interact.gml:864`), so `animal_statue_shared` covers it: a farmhand's statue reaches the host, the host's night pets the animals and uses one charge, and both keep the same charge. Playing it again in another game the same day only pets animals already petted |
| Auto feeder (large coop and barn) | fills the troughs from its own stock overnight | shared | same day-end code as the statue (`Stable.gml`), runs on the host; the feeder's stock syncs like a chest's | OK `auto_feeder_shared` (the farmhand's 20 seeds reach the host; one night fills 12 trough slots, 8 left on both) |
| Wild animals in the world (`NonPlayerAnimals.gml`: farm-animal kinds wandering outside the farm, picked each new day and on entering a room; some only once the player has unlocked that kind) | decorative, give nothing | - | each game picks its own (`npas_new_day`, `npas_room_start`; unseeded, AGENTS), and the unlock check reads the player's own unlocks, so players see different wild animals in the same place | Personal, look only (README: simulated by each game) |
| Where the animals walk | they wander at random, look for food on the farm | Stardew: the same for everyone | the game of the player who was in the place first moves them, the others follow (`am`); food an animal finds counts through `an` and the farm's changes | OK `animals_same_spot` (one in a menu, carried and put down by either, one leaves) |
| Carrying an animal (`ARI.held_animal_id`) | a player picks up a small animal and carries it | Stardew has no carrying | the carrier's `ps` sends the animal's own sprite as the held sprite, so the others see the animal in the carrier's hands (without cosmetics); where it is follows the animal's position updates | OK `held_animal_seen` (the farmhand's copy of the host holds the chick sprite; looked at with the playtest tools 2026-12-12: the chick is drawn above the carrier's head, as in their own game) |
| Daycare | move animals | shared | host decides | OK `daycare_guest_send`, `animal_move_race`; also `animal_move_guest`, `animal_move_three_players`, `daycare_in_snapshot` |
| Breeding (treats, 4 days) | | shared | a treat given in any game is sent in `an` (`bt`, `bw`); the host's new day pairs the animals | OK `breeding_farmhand` (the farmhand's treats start the egg in both coops); chickens hatch in the coop's incubators (`incubator_availability`), part of the same check |
| Animal Festival (Winter 10) | enter one small and one large animal; judged on hearts and coat | the animals are the host's, so both players enter from the same barn | each player enters in its own game | OK `animal_festival_entry`: both can enter the same animal of the host's and get the same prize tier (hearts reach the farmhand with the morning snapshot or each pet) |

## Town, progress and story

| Mechanic | Solo | Multiplayer rule | Mod | Status, proof |
| --- | --- | --- | --- | --- |
| Main story (seals, Caldarus, summit, ruins) | story scenes | Stardew: shared community center | the first to come to a scene starts it for everyone in the same place (`st`, `mt_story_scenes`); the others get what came of it when it is over (`sr`): seen, spells, quests, doors, hearts; a newcomer starts where the farm is (`qa`) | OK `full_story_1` to `full_story_3` (every scene and quest in order, scenes skipped) before that change. Built 2026-12-31, not run in the game yet: `story_apart`, `story_together` |
| World unlocks (34 in `world_mod.toml`: the bridge, beach bridge, stone refinery, thorny and Narrows stairs, Narrows rubble, town cracks, plaza, bell tower and its bell and door, general store, inn, mill and carpenter's shop inside and out, Hayden's farm, the player house, horse statue, Dragonsworn glade, the secret caves, the western ruins; story ones: Balor's room, priestess quarters, void seal portal) | world mods | shared | the host's are sent to all, a farmhand's go to the host | OK `progress_unlock`, `progress_unlock_by_guest` |
| Mines door | story scene removes the door object | shared | the removal reaches the farmhand with the next morning's snapshot | OK `mines_door_shared` (the same day the farmhand's door is still there) |
| Saturday Market | opens after `repair_the_bridge_pt_2`; each game picks its stalls in its new day | shared, everyone shops | the bridge is a world unlock, so the farmhand's market check passes too | OK `farmhand_unlocks`, `market_join_saturday`, `quest_box_shared` (same 4 stalls on both) |
| Deep Woods, Summit stairs | `destroy_vines_eastern_road`, `repair_the_summit_stairs` | shared | world unlocks | OK `farmhand_unlocks` |
| **Unlocks that are only the player's own scenes**: essence (`the_unusual_tree_pt_2`), Caldarus' statue and perks (same scene), "mines opened" (`unlocking_the_mines_pt_2`: request board entries, a letter), Lost and Found (`lost_and_found`), the tablets | `seen_cutscene` | Stardew: unlocks are world-wide | the host sends the unlock-only scenes it has seen (`wu` field `sc`); the farmhand marks them seen without playing them, and has met Caldarus | OK `farmhand_unlocks` (essence, statue, shrine, mines requests, Lost and Found, the three tablets) |
| Town rank (renown) | museum, shipping, quests raise it; gates Crown requests and rewards | Mistria has no Stardew equivalent | shared by default (DESIGN section 3): one rank for the farm, held by the host; a farmhand's museum and quest renown goes to the host each night (`rg`), the host sends the total (`rt`) and a lower player is raised the game's way (rank rewards in their own chest, rank quests); the host can keep ranks separate. A farmhand joining with a higher rank does not raise the farm (decided 2026-12-11, done) | OK `drop_at_the_wrong_moment` (a day's points survive a lost connection), `town_rank_shared` (the host's rank reaches the farmhand, the farmhand's donation reaches the host, the bin counted once), `town_rank_separate`; OK `town_rank_join` (the host's rank stays, the farmhand keeps its own) |
| Request board | daily requests | Stardew: Help Wanted progress is largely each player's own (wiki, Multiplayer) | the host's board (`rb`), sent anew every morning; a request taken or done counts for all (`qs`), for who has the board open once it is closed | OK `request_board_farmhand`, `full_quests`, `full_year_1` |
| Quests | letters, townspeople | story, town and board quests shared, the rest personal | story, town and request-board quests have one progress (`qs`); items go to the players in the same place, what the story needs (tools, the sealing scroll, the magic key) to everyone, also on coming back (`mt_story_needed`); heart quests, festivals and challenges are personal; a letter read late, or a hand-in window left open, does nothing to a quest the other moved on | OK `quest_both_hand_in`, `quest_box_shared`. Built 2026-12-31, not run in the game yet: `story_apart` |
| Museum | donate, sets give rewards | shared collection | shared; set reward to everyone online | OK `progress_museum`, `progress_museum_reward`, `progress_museum_reward_offline`, `progress_museum_offline` |
| Museum complete: the `complete_the_museum` quest and the museum achievements | the quest reads the museum itself (`Requirement.CompletedMuseum`, `MUSEUM_PROGRESS`); the fact `completed_museum` is rewritten by the game's fact refresh (`T2r.gml:87`); achievements are re-checked at every load | each player's quest finishes when the shared museum is full | the museum is shared (`mu`), so all three follow it; only the achievement pop-up waits until the player's next load if someone else donated the last item | OK (`museum_complete_shared`): the farmhand donates the last item of the host's museum, and it is complete in both games, also after a night; the late achievement is cosmetic |
| Deepest mine floor, elevator | | shared | shared | OK `progress_mine_depth` |
| Legendary fish (once per save) | | | personal, nothing synced | OK `legendary_fish_personal`: each player's own (`ARI.legendary_fish_caught`); the farmhand's catch is kept and does not use up the host's |

## Mines

| Mechanic | Solo | Multiplayer rule | Mod | Status, proof |
| --- | --- | --- | --- | --- |
| Floors, ladders | random layout | Stardew: shared floors | shared by default (`mines_own` in the host's tag switches it off): the same layout, and the ladder needs the same amount broken or beaten in every game | OK `mine_same_ladder`, `mine_same_floor_perks` (players with different perks), `mine_host_alone_first` (the host was there first, alone), `mine_same_floor`, `mine_different_floors`; also `mine_floor_late_arrival`, `mines_restored_before_guest`, `mines_setting_kept` |
| Floor kinds (`DungeonImpl`: standard, enemy, fountain, interact, ladder choice, offering, treasure, ritual) | the floor's kind comes with its layout | Stardew: one floor, shared | the kind is part of the host's itinerary, so a shared floor has the same kind for both. On an enemy floor the ladder opens when the monsters are cleared, and a kill counts for everyone; the ladder is each player's own | Enemy floor tested (`mine_enemy_floor`, `mine_arena_chest`; once won it has no second fight that day, `mine_arena_stays_won`): the monsters are the same and a kill counts for both, but each game notices for itself that none is left, and opens its own ladder and chest (the test clears each game apart, with a dev command that sends no kills). The locked reward chest's tier is seeded from the host's mine seed and floor, so both games have the same chest. Other kinds untested |
| Rocks | break for ore | shared on a shared floor | yes | OK `mine_rock_shared`; two players breaking the same thing at once get its drops once: `fell_at_once` |
| Treasure chests on a floor (wood to gold; ore and extras inside) | opening sets the chest's `is_open` and drops the loot | Stardew: a second player has reported opening a chest another already opened (Steam forum; not a firm rule) | the opened chest syncs like other floor objects | OK `mine_chest_shared`, `mine_chest_hit` (the host opens it; it is open for the farmhand, so it cannot be looted twice) |
| Monsters, their drops | | Stardew: shared | the same monsters on a shared floor (built from the host's seed, numbered in spawn order); a kill is sent (`mk`) and the other games remove that monster; what it leaves lies there for everyone, as any dropped item, and each coin pays once. One player's game thinks for each monster (the nearest player's, or whoever hit it last) and the others move it along (`mv` `mo` `mh`) | OK `monster_drops`, `monsters_together`, `monsters_shared`, `monsters_two_at_once` (a kill by either player removes the monster in the other game, once); `monsters_special` (one that splits, the rock stack, the mimic, what a monster throws is seen by both, a player in a menu hands its monsters on); `monster_spirit_wakes` (one handed on while paused moves on again and shoots). Not tried by hand with real sword kills; after the session ends there, `monsters_after_drop` |
| Treasure rooms, chests, ritual chamber (one a day) | a player's own perk (Treasure Hunter, Lost to History) swaps one floor of their run for the room, under the same floor number | each player's own | a room of its own in shared mines | OK `mine_treasure_room`: a side room is its own room in shared mines (by floor and room), so the farmhand's treasure room and the host's real floor do not change each other, nor do a treasure and a ritual room on the same floor number |
| Elevator, teleport chalice | | | personal | OK for the elevator: it lists floors from the deepest floor reached, which is shared (`progress_mine_depth`); the chalice is an item in the player's own inventory |

## People

| Mechanic | Solo | Multiplayer rule | Mod | Status, proof |
| --- | --- | --- | --- | --- |
| Friendship, gifts (one a day each) | hearts | personal | personal | Personal |
| Heart events | at 2/4/6/8/10 hearts | personal | play for the player who triggers them | OK `progress_heart_event_personal`, `progress_heart_event_host_keeps` |
| World changes inside personal scenes (scene commands `__chop_node`, `__pick_node`, `trigger_scene_object_removals`, `set_weather`, `spawn_animal` in `mist_scripts/`) | a scene edits the grid or the weather | - | almost all are in story scenes, which every game plays: a tree or door taken away twice is harmless, and the animals in them are only actors. In the personal scenes a farmhand plays: March's 8-heart event picks one node (`__pick_node(pick_axe_gold, 28, 40)`, before its first `scene()`, so in the room the scene starts in); the children scenes set the weather for the scene and reset it after. A node broken in a farmhand's game is sent like any edit | OK (`march_hearts_pick`): the rock at (28, 40) picked while the farmhand's March scene plays is gone for the host too. The rig runs the scene's `pick_node` itself and skips the scene: clicking through this scene trips the game's textbox assert (`TextboxMenu.gml:979`) in a single game with no session too, so that crash is the rig's clicking, not the mod |
| Dating (weekend dates) | scenes | personal | scenes freeze only that player | OK `date_farmhand`: the farmhand's date plays, raises their hearts and history only; the host plays on |
| Marriage, wedding day | spouse moves into the farmhouse; townsfolk care for the farm that day | Stardew: each player can marry, spouse in their cabin | the spouse moves into the host's house (see "Where the farmhand lives", a decision); the wedding day's farm care runs in the marrying player's game | OK `child_farmhand` (the wedding plays from code to its end: married to Juniper, the farmhand's day ends, one night for both) and the playtest tool; the farmhand's "Waiting for the host's morning" popup stays away from a morning scene (`morning_scene_popup`). Proposing takes only the proposer's own rings: rings in shared chests are put back (`proposal_ring`) |
| Children | two weeks after the wedding | personal | personal; the child lives in the host's house | OK `child_farmhand` (manual, ~9 min): a real wedding, then the stork scene to its end (naming, the baby tutorial); spouse and child are the farmhand's only, both games keep one calendar; no morning popup over the scene (`morning_scene_popup`) |
| NPC movement | schedules; at each stop the game picks what they do at random | each game simulates its own | the host's schedules in every game (`vs`), run by the shared clock, and what the host's villagers picked there (`va`) | OK `villagers_together`, `villagers_same_spot`; a few steps apart on the way is possible |
| Festivals | see the next section | | | |
| Mail | letters each morning (207 in `letters.toml`; 106 carry items, 67 start a quest) | personal, as Stardew's mailbox per player | personal; letters gated on a relationship status (29, `world_fact_is`) follow the farmhand's own relationships, and those gated on the Deep Woods unlock (3) reach a farmhand once the host has opened it | Personal |

## Festivals and weekly events

Dates from `fiddle/festivals.toml` and the wiki. Each game runs the festival
in its own copy of town; the clock stays the session's.

| Mechanic | Solo | Multiplayer rule | Mod | Status, proof |
| --- | --- | --- | --- | --- |
| Spring Festival (Spring 17; intro Spring 14) | collect Breath of Spring before the day, Celine ranks the amount; stalls (Nora and Holt, Adeline and Elsie, Maple) | Stardew: one shared event, each player's own score | the collecting quest and the ranking are each player's; stalls are the game's own in each game | Morning OK `festival_morning`; announcement OK `festival_quests` (both get the Breath of Spring quest); ranking OK `festival_ranking` (first place for the farmhand, third for the host, each in their own game)  |
| Shooting Star Festival (Summer 28) | brooch in the morning; invite a datable person (4 hearts); at night a scene on the summit, then **the day ends** | everyone's day ends together | the scene ends the day in that player's game only; the night code holds the summary until all are ready | OK `night_festival_scene` (farmhand watches the stars and waits, host plays on, one night for both) |
| Harvest Festival (Fall 10; announced Fall 7) | gather Queen Berries, Reina ranks them; stalls; dance with a partner (4 hearts) | each player's own score and partner | personal | Announcement OK `festival_quests` (both get the Queen Berry quest); ranking OK `festival_ranking` (each player gets the placement for their own score)  |
| Joining on a festival day | - | a late joiner should be able to go (reference games not checked for this case) | the joiner gets the host's day and time. The festival's town is built on entering a room when the date matches (`festival_room_start`, `is_today`), so that follows the shared calendar. But the festival's quest (`associated_quest`, e.g. the Queen Berry quest) and its facts start in `Festival.new_day` (`Festivals.gml:347`): a farmhand who joins mid-day and did not run that day's new day may lack the quest and so the scored activity | OK `festival_join_late` (the same catch-up runs when a new farmhand's game takes a later date) |
| Animal Festival (Winter 10; announced Winter 7) | enter one small and one large animal, prizes are cosmetics and decor | the host's animals, each player may enter | the prize and the entry are personal | OK `animal_festival_entry` (entry and judging score), `animal_ribbon` (the ribbon is the animal's, for everyone), `animal_festival_scene` (the judging plays to its end in both games; passes in the full suite with the rig's fixed `textbox_next`) |
| Festival setup days, no wedding on them (1.0.3) | | | | Personal (follows the calendar) |
| Friday night at the Inn | townsfolk gather at the Inn | shared | the host's schedules in every game (`vs`) | OK `friday_inn`: the same townsfolk at the Inn in both games (every townsperson in the same place) |
| Dates (Saturday and Sunday; inn meal, Deep Woods picnic, beach, park, gem cutting, bathhouse) | scenes with the partner | personal | the scene freezes only that player | OK `date_farmhand` (park date) |
| Birthdays | gifts count double | personal | personal | Personal |

## Shops and money

| Mechanic | Solo | Multiplayer rule | Mod | Status, proof |
| --- | --- | --- | --- | --- |
| Buying (General Store, Blacksmith, Carpenter, Hayden, Clinic, Inn, Tackle shop, Balor's Wagon, market and festival stalls; 17 stores in `stores.toml`) | gold for items | Stardew: not confirmed whether shop stock is shared | gold goes through the wallet; the daily random stock is seeded by the farm's id + day (`Stores.gml:132`), which a farmhand shares; entries with requirements (rank, story) are checked per player | OK `shop_stock_same` (6 stores, same items on day 1); with different progress the farmhand sees only what their own requirements allow |
| "One a day" and "one a year" items (recipes, rare stock; `annual_item_purchase_bans`, reset each new year) | `item_was_purchased_today` and the yearly bans read the player's own lists | Stardew: one for the farm | each player can buy one | Personal (differs from Stardew) |
| Tool upgrades at the Blacksmith | tool away for days | personal | personal | Personal |
| Selling to shops, shipping bin | | | wallet | See "Shipping bin" above |

## Skills and the player

| Mechanic | Solo | Multiplayer rule | Mod | Status, proof |
| --- | --- | --- | --- | --- |
| Skills, XP, perks (Caldarus' statue) | | personal | personal | Personal |
| Perks used while acting (Lumberjack, Earth Breaker, Heavy Duty, Harvest Time, Prepared Picker, Natural Beauty, Reclaimer, ...: `GridActions`, `Crops.gml`, `Digsite.gml`, `Breakables.gml`) | read when the player chops, mines, harvests, digs | the acting player's | each game reads its own player's perks | Personal, works as solo |
| Ranching XP and animal unlocks (`ARI.gain_xp` in `Animal.gml`, `Stable.gml`; `animal_variant_unlocks`, `animal_cosmetic_unlocks`) | petting, feeding, a heart level gained, a birth | Stardew: XP to whoever does the work | petting and feeding give XP to the player who does it. What the night brings (hearts reached, pairs, a newborn's coat) goes to every player online as the host's night worked it out (`ra`) | Built 2026-12-31, not run in the game yet: `ranch_night_everyone` |
| Perks used at night on the farm (Barnyard Bounty 1-3, Eggstra, Gemini Season, Close Bond 1-2, Currency of Care 2, True Trust, Welcome Home 1-2: `Stable.gml`, `Animal.gml`; Deliberate Debris 1-2: `NewDay.gml`, `NewSeason.gml`) | read in the new day for the animals and the farm's debris | the farm's night | the host's game runs the night: a farmhand sends its ranching perks (`pk`) and the host holds every online player's during the summary (`mt_progress_perks_hold`), giving its own back at the new day. True Trust and Welcome Home (`Animal.gml`) are not shared | OK `night_perk_farmhand` (the farmhand's Close Bond gives a petted, fed chicken +2 overnight, as the host's does). Decision 10 below |
| Inventory, tools, armor, song crystals | | personal | personal; a farmhand gets the tools (and first seeds) of the story scenes and quests the farm is past, once | OK `farmhand_start_tools` |
| Crafting at the stations (woodworking, cooking, blacksmithing, dragon forging, the Mill: `RecipeContext`) | from the bag and every chest; a recipe with a duration jumps the clock | personal recipes, shared chests | yes | OK `craft_from_chest` |
| Spells, mana | | personal | personal; rain shared | OK `rain_spell_local` |
| Growth spell (crops in 3x3 fully grown, trees one stage) | changes the crop and tree objects | shared, as any change to the farm | the changed objects are sent as the game's own save data for them (`mt_sync_object_data`), like any edit | OK (`growth_spell_shared`): a farmhand's full cast grows all nine turnips around them to full, and the host has the same stages. Game quirk, not the mod: grass beside fresh crops makes `level_up_grass` throw and stops the cast for the rest of the area, in a single game too |
| Fire breath spell (destroys objects and monsters for a while) | breaks grid objects as a tool does | shared on the farm; monsters are shared in the mines | like a bomb (`bomb_shared`); fruit trees: see "The game's own settings" | OK on the farm (`fire_breath_shared`): rocks a farmhand's breath breaks are gone for the host, the ones out of reach stay on both. Monsters not tested |
| Full restore, sacred light (lights dark Ruins floors) | the caster's stamina and HP; the caster's own view | personal | nothing shared | Personal |
| Fishing, bug catching, foraging | | personal catches, shared forage | catches personal; forage is grid objects | Forage OK `town_after_night` (same forage in town, beach and roads) and `live_changes` (picked forage is gone for all); catches go to the player's own inventory; also `forage_lists_not_growing` |
| Archaeology: dig spots, artifacts | dig spots appear in the new day; artifacts go to the museum | shared spots, shared museum | spots are grid objects (the host's new day), donations shared | Dig spots OK `town_after_night`; donations OK `progress_museum` |
| Bathhouse | restores stamina | personal | personal | Personal |
| Achievements, almanac | Steam / the player's | personal | personal | Personal |
| Town farm plots (`NpcFarming.gml`) | townsfolk crops grow each new day | shared | the host's new day; farmhands get town grids in the snapshot | OK `town_after_night` (the town grid is the same after two nights) |
| Pet | arrives in the story | Stardew: the host's pet | the host's pet; farmhands have none, and see and pet the host's pet when they are in the same place (`pp`; position and sprite in the host's pose: `px` `py` `ps` `pi` `pf`) | OK `pet_host_only` (after a night the farmhand still has no pet), `pet_seen` (the farmhand sees the host's pet and its copy uses the coat palette). Looked at (2026-12-13): the cat is drawn in the host's house and the farmhand's copy has the host's coat: the pose also carries the coat palette (`pl` `pli`) and the copy is drawn through a game renderable with the animal draw kind, as the player's own object draws a mount (the first try, a plain sprite, had the wrong colour). A farmhand can pet it (`pp`, its hearts count once a day; no scenario), not feed it |
| Horse / mount (horse statue; Mistmare, giant chicken) | personal | personal | drawn for the others: the rider's `ps` carries the mount's sprite (`mn`, and `mt` for its front part), the pose its frame and the rider's lift (`mf`, `mox`, `moy`), its colour and what it wears (`ml` `mli` `mc` `mtc`); the other game draws it under the rider with the depth sub-offsets the game uses | OK `mount_not_shared`: the farmhand sees the host in the riding pose on Mistmare, and the mount is gone when the host gets off. Looked at (2026-12-13, playtest): the rider sits on the mount. Checked with Mistmare only; the giant chickens use the same fields |
| Gold | | shared by default, separate if the host chooses (DESIGN section 6); a farm hosted before 1.7 keeps the mode it had | host's ledger | OK `new_farm_hosts` (a new farm starts shared), `host_from_title`, `wallet_*` scenarios; also `money_faint_no_early_pay`, `money_offline_spend_shared`, `money_switch_at_night`, `wallet_switch_alone` |
| A shared-wallet purchase the balance cannot cover | | Stardew: the shop refuses | the shop checks the balance the buyer's game knows, so it refuses as in solo. Only when somebody else spent the gold in the same moment is the item already in the bag: its cost then comes out of the buyer's next earnings, also after a restart | Known, accepted; OK `wallet_shared_refused_spend` |
| Character look | creation screen | personal | yes | OK `farmhand_customize`, `farmhand_look_kept` |

## Smaller systems

Sorted by where the game saves them (`SaveGame.gml`): the `gamedata` part is
the world, the `player` part is the character. A farmhand keeps its own
`gamedata` values except what the mod sends (grids, calendar, weather, museum,
mine depth, daycare, world unlocks), so a world value the mod does not send
stays the farmhand's own.

| Mechanic | Saved in | Mod | Status |
| --- | --- | --- | --- |
| Wishing well (one wish, `used_wishing_well`) | player | personal | Personal: each player gets their own wish |
| World fountains, Ate the soup | player | personal | Personal |
| Date photos (`DATE_PHOTOS`, save section `date_photos`; the photo items are placeable, `date_photo_*` in `dating.toml`, and a placed one keeps an index into its owner's list, `node.date_photo`, `Furniture.gml:651`) | player | each player's own photos. A photo a farmhand places in the shared house sends that index with the object; another player who looks at it (`Interact.gml:494`) sees their own photo at that index, or a placeholder if they have fewer (`spawn_date_photo` checks the range, no crash), and picking it up (`Pick.gml:495`) makes an item pointing into the picker's list | each player's own photos. A photo hangs on a wall (`rule_grid = "W"`, `furniture.toml`) and shows a fixed frame sprite for its date kind; only viewing it reads the picture, by index into the viewer's own list (`Interact.gml:494`): another player sees their own photo at that index, or a placeholder if they have fewer (`spawn_date_photo` checks the range, no crash). The house is shared (the host's, DESIGN section 2), so a photo a farmhand hangs there is seen by everyone; picking it up (`Pick.gml:495`) makes an item pointing into the picker's list | OK for a photo hung while others are online: `wo` carries the picture (`dp`) and the receiver points at its own entry, `date_photo_shared` (2026-12-13; an apiary stands in for the wall object). A photo already hung when a player joins: the host sends the hung photos again with their pictures once the snapshot is applied (`wa`), `date_photo_join`. A photo card on the ground or in a chest carries its picture (`dpp`) OK `date_photo_item`, `date_photo_chest` |
| Perpetual soup pot (placed object; one bowl a day, `ARI.ate_perpetual_soup_today`) | the object: world; the bowl: player | shared pot, each player eats once a day | Personal use of a shared object (from the scripts, `Furniture.gml:1035`) |
| Tesserae Tree (Flora wing reward; placed furniture, counts days in `day_count`; using it drops 10 coins of 10 gold each and resets the count, `Interact.gml:312`, `Grid.gml:422`) | the object: world; the coins: loose items | shared tree; whoever picks up a coin gets its gold; the coins sync as dropped items (one pickup each). The reset count is part of the object's save data (`day_count`, `Grid.gml:1401`), which the mod sends when an object changes (`mt_sync_object_data`), so the others see the tree reset; only two players shaking it within that moment could both harvest | OK `tesserae_shared`: a guest asks the host (`tq`/`tg`) and shakes only when granted, so one ready tree gives 10 coins even when both press at once; when the connection drops before it was shaken, the tree is ready again (`drop_at_the_wrong_moment`) |
| Bug pheromones and pheromone-only bugs (Ant Queen, Biggest Beetle: `pheromones_only` in `bugs.toml`; made in a Terrarium) | using pheromones spawns special bugs | Stardew: fish and bugs spawn per player; bugs spawn in each game on its own, so only the player who used the pheromones sees and catches them | Personal (from the data), like fish schools |
| Cooking as a skill (kitchen tiers bought from the Carpenter, recipes, food restoring health and stamina) | cook at a kitchen in the house | Stardew: kitchen in each cabin; recipes, XP and food are personal; the kitchens are furniture in the host's house that everyone can cook at (crafting row, `craft_from_chest`) | Personal; cooking at the host's kitchen OK |
| Other special objects (`Interact.gml`): Espresso machine (a Speedy espresso, once a day per player), baby cradle, Juniper's protection scroll (text only), the construction site's turn-in box (`StableCraftingTable`, see Buildings) |  | shared objects, personal use; espresso: personal once a day (`used_object_today`); the cradle draws the baby from each game's own `ARI.children`, so a farmhand's baby in the shared cradle is seen only by the farmhand | Personal; espresso tested (`once_a_day_shared_object`: each player uses the shared machine once a day). The cradle is look only (untested) |
| Items opened or used from the bag (treasure boxes wood to gold and the Abyssal chest, purses and tree coins that give gold, essence stones, unidentified artifacts, pet and animal cosmetics, oils, recipes, songs, date unlocks, inventory upgrades, cracking big eggs, unpacking bundles: `ItemUse` in `Items.gml`; the placing uses, seeds, saplings, grass seed, path tiles and objects, are farm edits, see Farm) | | personal: what comes out goes to the user; gold from a purse or coin goes through the wallet like any earning | Personal; the gold follows the wallet rules (OK by the wallet scenarios) |
| Health and stamina orbs (`create_morsel`, from restoring furniture and some scenes) | small orbs that fly to the player | only in the game of the player who caused them; not sent (the mod has no morsel sync), so the others do not see them | Personal, look only |
| Spouse's 10-heart gifts as furniture (Adeline's planner, Balor's gem, Celine's flower, ...: `restoration` in `furniture.toml`) | the object: world | each placed gift restores health and stamina when used, once a day per player (`used_object_today`) | OK (`once_a_day_shared_object`): Adeline's planner placed by the host in the shared house is used once by the farmhand and once by the host the same day, and stays in both games |
| Animal toys (seesaw, ball, hot spring, gramophone) | farm objects | shared objects; the animals playing with them are drawn by each game's own animal behaviour | Shared object, look only (from the scripts) |
| Pet dishes | farm objects | the host's pet eats from them | follows the pet, the host's |
| Story guests (Wiscar, Wynne, Darren, Linnet, the great bird: `fiddle/cameos`) | only in story scenes | follows the story | with the story, for everyone (`st`) |
| Chicken statue rolls (gold animal statue scrolls) | rolled when used | the item goes to whoever uses it | Personal |
| Lost and found (items left behind) | player | personal; on Mondays what lies about on the farm goes into the host's box only (`season_crops_once`); the box only opens after the player's own `lost_and_found` scene | OK `farmhand_unlocks`: the farmhand's box opens once the host has seen `lost_and_found` |
| Gossip (once a day) | player | personal | Personal |
| Bell sound, ocarina songs (`song_unlocks`; the Bell Tower's chosen sound is `ARI.bell_sound`) | player | personal: the wiki calls it town-wide, but the game keeps it in the player's save | Personal |
| Almanac, achievements, tutorials seen | player / the platform | personal | Personal |
| Cosmetics, presets, animal and pet skins | player | personal | Personal |
| Infusions (item upgrades) | on the item | travels with the item | Personal |
| Essence stones, teleport chalice | items | personal | Personal |
| Crown requests (`crown_cooldown`, rank 40) | player | personal requests, opened by the shared town rank | OK (follows town rank, see above) |
| Tali's and Stillwell's challenges | quests | personal | Personal |
| Mine treasure, ritual and arena rooms seen today | player | personal: each player with the perk gets their own room | OK as designed (perk-based, per player); see the treasure rooms above |
| Legendary fish caught (`legendary_fish_caught`) | player | personal: each player can catch each legendary fish once | Personal (differs from "once per save"); OK `legendary_fish_personal` |
| Secret areas: Narrows cave, beach, tower (`secret_*`) | player flag + world unlock | the opening is shared as a world unlock | OK `secret_caves_shared` (Narrows and beach caves open for the farmhand) |
| Secret area chests (Narrows: Ocarina Sprite Statue; beach: Water Sprite Statue; tower: song crystal) | player (`secret_beach`, `secret_narrows`, `secret_tower` count what was taken) | personal: the chest refills from the player's own count, so each player loots it once; the loot drops as loose items, which the other player could pick up if standing there | OK `secret_chest_personal` (the mod never sends `TreasureChestSecret`, so each game opens its own chest: both players get one statue; the loot drops as loose items, which the other player may pick up if standing there) |
| Seals (offerings in `SEAL_INVENTORIES`) | world | shared: what one offers lies there for the others and for a newcomer (`se`, `qa`); the host adds it up, what is too much goes back to who gave it; the scene and quest that follow are played together (`st` `qs`); an open tablet closes when the other gave the last thing | OK `seal_offered_together` |
| Summit, shooting stars | world unlock (`unlocked_summit`) + scene | the stairs are a world unlock; shooting stars are only drawn | OK `night_festival_scene` (a farmhand at the Shooting Star festival) |
| Fish trap haul (`fish_trap_rarity`, `fish_trap_timestamp`) | world | shared: one trap; a bait or an emptying is sent at once (`ft`), and the host sends it to newcomers and every morning | OK `fish_trap_once` (the host's bait shows for the farmhand; the farmhand's haul empties it for the host) |
| Apiaries, terrariums | farm objects | shared like machines | OK `apiary_shared`, `factory_collect_farmhand`. (There are no trellis crops in v1.0.8: "trellis" is only a wallpaper.) |
| Things growing back (grass, debris) | the host's new day | shared | OK `town_after_night`, `host_new_day` |
| Mist sight (`active_mist_sight`), props | world | not sent | OK `mist_sight_personal`: a perk; each player with it gets their own spot |
| Pet (`pet` in the world part) | world | the host's pet; farmhands have none, and see it drawn | OK `pet_host_only`, `pet_seen` |
| Mount | player | personal, drawn for others | OK `mount_not_shared` |
| Dates, date history, festival date partner | player | personal | OK `date_farmhand` (history personal); festival dance partner not played |
| Fish schools and dive spots (`obj_fish_school`, `obj_divespot`) | spawned in each game by its own fish spawners | personal: each game has its own; a catch goes to the catcher's bag, so nothing can be taken twice | Personal, as decided (DESIGN decision 7), from the code: they are object instances, not grid objects, and the mod sends only grid changes, so nothing of them reaches another game (no scenario: it could only show that nothing is sent) |
| Lightning, storms | drawn only (`obj_lightning` destroys itself, touches no object) | nothing to share; the weather is | Nothing to do (`Weather.gml`) |
| Spouse chores | Mistria's spouse does no farm work (no chores in `NewDay.gml`; `spouse.toml` is times and wedding guests) | nothing to share | Nothing to do |
| Wedding, proposal, children (`wedding_date`, `children`) | player | personal, but the spouse and children live in the host's house | OK `child_farmhand` (wedding, then a child), `proposal_ring`, `proposal_ring_alone`, `wedding_missed`, `wedding_missed_next_season`, `couple_date_other_farm`, `morning_scene_popup` |
| Daily "used today" flags (`used_object_today`, `has_left_house_today`) | player | personal | Personal; cleared by the catch-up when a game takes a later day from the snapshot (OK `rejoin_daily_flags`) |
| Game stats (`game_stats`: income by kind, items sold and acquired, monsters killed, playtime) | player | personal: each player's own record, as Stardew keeps per-player stats | Personal |
| Renown reward chest (`renown_reward_inventory`, `Menu.RenownChest`) | player | personal: rank rewards land in the chest of the player who was raised | Personal (town rank row) |
| Quest log, journal, relationships and baby journal screens | player | personal views of personal data | Personal |

Not mechanics, left out: the "hound" file (a map helper for the game's own
code), lights, shadows, camera, fonts, footsteps.

## How the reference games do it, and the decisions

Fields of Mistria has no multiplayer of its own, so each rule follows the
closest co-op game. What they do (checked 2026-12-11; the Stardew wiki
refuses automated reading, so Stardew points come from its pages' search
snippets and guides):

- **World progress belongs to the world.** Terraria keeps Hardmode and each
  boss's first kill per world; a character keeps only its items when it joins
  another world. Minecraft keeps advancements per world. Stardew shares
  Golden Walnuts and the perfection score. Here: museum, mine depth, world
  unlocks, town rank and town upgrades are the farm's (DESIGN section 3).
- **The character belongs to the player.** Stardew keeps inventory, skills,
  energy, mail and friendship per farmhand, and a farmhand cannot play
  without the host. Here the same, and a farmhand save belongs to one farm.
- **Night.** Stardew: everyone must sleep. Minecraft: a game rule
  (`players_sleeping_percentage`) sets the share. Here: everyone,
  or most if the host chooses that.
- **Pause.** Minecraft players cannot pause a multiplayer game; Stardew's
  host can. Here: nobody does.

Decisions (2026-12-11):

1. **Town rank and town upgrades: the farm's** (the maintainer). A joining
   farmhand's higher rank stays their own.
2. **Pet: the host's**: Stardew's starting pet is the farm's (1.6 adds more
   pets bought from Marnie; Mistria has only the one story pet). The
   others see it (`pet_seen`) and can pet it.
3. **Mounts: each player's own and drawn for the others**, as Stardew's
   horses are. Done 2026-12-13 (`mount_not_shared`).
4. **One townsperson marries one player**, as in Stardew (one player per
   villager; here the first proposal the host records wins). Done: each player sends who they are engaged or married to and
   the romance choice with that townsperson is locked for the others.
   Players can also marry each other (`MtCouple.gml`, `marry_player`, `wedding_uneven`, `wedding_connection_lost`, `proposal_too_late`, `couple_child`, `child_parent_leaves`): proposal, day, wedding scene, kiss, children.
   Not as with the town: no dream of the great bird and no stork scene, a child is asked for in the panel and named in the morning.
5. **Monsters on a shared mine floor: shared, drops to whoever picks them up**,
   as in Stardew's shared floors; Terraria gives each player their own boss
   bag. Done 2026-12-13 (`mk`, `monsters_shared`): a kill counts for all; since 1.7.1 the drops lie there for both (`monster_drops`).
6. **Text chat**: all three games have one. Done: a small chat in the
   Multiplayer panel (`ch`).
7. **Fish schools, dive spots, "one a day" shop items: each player's own.**
   They cost nothing shared and no item can be taken twice.
8. **Crafting with a duration (2 hours at the forge, 10 minutes at the
   Mill): the result at once, the shared clock does not jump** (DESIGN
   section 4). One player cannot skip everyone's time. Stardew has no
   time-skipping crafting (machines run on the clock), Minecraft's furnaces
   run in real time; making the crafter wait the time out would match them
   better but needs a waiting screen. Kept as it is.
9. **Shipping bin with separate wallets: split evenly between the players
   online** (DESIGN section 6). Stardew pays each player for what they put
   in. The even split is simpler and needs no record of who put what, but a
   player who shipped nothing earns as much as one who shipped a lot.
   Decided 2026-12-12: stays. Replaced 2026-12-31, see below.
10. **Night perks on shared animals and debris: count a perk if any player
   of the farm has it**, as Terraria counts what either player
   did. Done 2026-12-12 (`pk`).

Decisions (2026-12-31, the maintainer, asked topic by topic). The tables above say
what the mod does today; **built** was not run in the game yet ([TODO.md](../TODO.md)).
Rule of thumb: as in Stardew's co-op, and otherwise as the game is alone.

| Topic | Decision | State |
| --- | --- | --- |
| Clock and menus | runs on, but stands still while every player has a menu open | built |
| Going to bed | everyone by default, "most" stays an option; whoever is in bed is safe at 2:00 | as it is |
| Out of health | the clinic scene, then awake at home at once, the same day, with 75 % health and three quarters of the stamina that was left (the game sets it to 0 on dying, so it has to be noted before); nothing else is lost. Alone (scripts, `obj_ari.gml` `should_die`, `AriUtils.gml` `wake_up_sequence`): a scene at Valen's clinic, the day ends, the player wakes at 10:00 with 75 % health and stamina; no gold and no items are lost. The oversleep setting off or a protection scroll takes the cost away, and the fairy effect revives with half health on the spot | built |
| Kick, ban | both, in the Multiplayer panel | built |
| Permissions | none, everyone is trusted | as it is |
| House | everyone lives in the host's | as it is |
| House upgrades | anyone (replaces "only the host"); renaming and removing buildings stays with the host | built |
| Selling animals | anyone | as it is |
| Pet | the host's | as it is |
| Animals' overnight experience and coat colours | every player online (closes the gap in "Skills and the player") | built |
| Monsters | as strong as alone | as it is |
| Loot | whoever picks it up | as it is |
| Items the story needs | every player, one who was offline on coming back | built: tools, the sealing scroll and the magic key (`mt_story_needed`) |
| Deepest mine floor | shared | as it is |
| Story scenes | play for the players in the same place, the others get the result | built |
| Quest items | the players who were there | built |
| Marriage | as alone, one partner each; players can also marry each other | as it is |
| Crafting with a duration | the clock moves for everyone, only the crafter sees the animation (replaces decision 8) | built |
| Late joiners | the story's tools, skills from zero, gear from friends | as it is |
| Shipping bin | separate money: pays whoever put the item in (replaces decision 9); shared money: into the one pot | built |
