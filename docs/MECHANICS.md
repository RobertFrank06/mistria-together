# Fields of Mistria mechanics in multiplayer

Every system of the game, what should happen when two or more people play one
farm, what the mod does, and the proof. Written 2026-12-09 for 1.6.2; festivals, shops and visitors added the same day.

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
  Version History, Category:Store). Fields of
  Mistria has no official multiplayer, so the multiplayer rule below is
  Stardew Valley's co-op unless `DESIGN.md` says otherwise.
- **The test rig**: scenario names in the Proof column run real games against
  each other (`tools/gametest.py run <name>`).
- **Not** a playthrough. Nobody has played a full in-game week with two
  people yet. The rig drives the game through test commands; it does not play
  it the way a person does. Lines marked "untested" are reasoning from the
  scripts, not seen in a game.

Status: **OK** tested and works. **Untested** the mod handles it, no scenario
proves it. **Gap** does not work as a player would expect, or probably does
not. **Personal** each player has their own, on purpose (as in Stardew).

## The big picture

The host's save is the world: the farm, the town's state, buildings, animals,
chests, calendar, weather, museum. Each farmhand keeps a character: bag,
gold (recorded in the host's save), skills, relationships, quests, story,
renown, mail. This is how Stardew Valley co-op works, and the mod follows it.

One thing differs from Stardew and matters most: in Mistria a lot of what
you can *do* is unlocked by **story scenes you have seen yourself**
(`seen_cutscene` requirements), and a farmhand plays **without the main
story** (`DESIGN.md` section 3, X50). The mod shares the visible world
changes (repaired bridge, opened mine door) but not the player's own scene
history. Several of the gaps below come from that.

## Day and time

| Mechanic | Solo | Multiplayer rule | Mod | Status, proof |
| --- | --- | --- | --- | --- |
| Clock | 6:00 to 2:00, about 12.5 min a day (longer in settings) | one session clock; menus do not stop it | host's clock, others follow; host's day length | OK `clock_guest_menu`, `clock_host_menu`, `clock_day_length` |
| Pause | menus pause | only the host pauses everyone (F9) | yes | OK `clock_host_pause` |
| Time skips | timed recipes, scene time jumps, oversleeping jump the clock | they do not move the shared clock | yes | OK `clock_no_skip`, `scene_clock_runs` |
| Going to bed | ends the day | everyone must be in bed | "ready" list, night starts when all are | OK `night_both_sleep`, `night_one_waits` |
| Passing out at 2:00, dying in the mines | wake at 10:00 with 75 % | the same, for each player | yes | OK `night_two_am`, `night_faint_holds`, `night_host_faints` |
| Overnight summary, shipping payout | summary screen, bin sold | each player sees their own; bin split (separate wallets) | yes | OK `money_bin_split`, `night_drop_at_summary` |
| Renown level-up at night | reward popup in the summary | each player's own | yes | OK `night_renown_level_up` |
| New day: crops grow, wither at season end, forage, dig sites, weather | `new_day()` | the host's world for all | host runs it, farmhands adopt the snapshot | OK `host_new_day`, `join_snapshot` |
| Weather and forecast | daily, rain waters crops | shared | yes; a rain spell is copied without watering twice | OK `rain_spell_local` |
| Seasons, new year | day 28 ends a season | shared | follows the calendar | OK `season_change` (spring to summer), `new_year` (Winter 28 to Spring 1 of year two, same world) |

## Farm

| Mechanic | Solo | Multiplayer rule | Mod | Status, proof |
| --- | --- | --- | --- | --- |
| Tilling, watering, planting, harvesting | grid changes | shared live | changes go through the host | OK `live_changes`, `live_conflict` |
| Two players on one crop at once | - | one wins | the host's order wins; both may get the item | Known, accepted (README) |
| Trees, rocks, debris | grid objects | shared | yes | OK `live_changes` |
| Placing objects, fences, machines | grid objects | shared | yes, retried when someone stands on the spot | OK `live_place_refused` |
| Chests | storage | shared, one player at a time | chest lock | OK `chest_lock`, `chest_change_far_room` |
| Shipping bin | sold overnight | shared bin, value split or pooled | yes | OK `money_bin_split`, `money_empty_bin` |
| Machines / processors (keg-like, furnace, apiary, terrarium) | put in, wait, collect | shared, whoever collects gets it | contents synced as farm objects | OK `apiary_shared` (contents both ways) |
| Dropped items | on the ground | one player picks up | host decides | OK `items_pickup_once`, `items_no_duplicate` |
| Items the game leaves in an empty room (`lost_items`: animal products, pet gifts, quest rewards at home, things that break with nobody there) | kept per room, appear when you enter | shared | the host's game keeps them; not in the snapshot | **Gap**, see Animals products |
| Rugs, paths | own layer | shared | yes | OK `live_rugs` |
| Farm expansion | Carpenter, 40,000t | host's | `farm_expanded` in the snapshot; each game blocks the entry at load | **Gap**, `farm_expansion`: the farmhand is never blocked, so they walk into the field before anyone buys it; after the purchase they get it the next morning (TODO 1d) |

## Buildings and the house

| Mechanic | Solo | Multiplayer rule | Mod | Status, proof |
| --- | --- | --- | --- | --- |
| Coops, barns, greenhouses, large chests | blueprint, fill the box, Build | shared; Stardew lets anyone build | only the host finishes; a farmhand's Build asks the host | OK `building_guest_build`, `building_guest_build_refused` |
| Removing, renaming a building | | host | host only, the farmhand is told | OK `building_host_remove`, `building_sign_guest` |
| House upgrades (4 tiers) | Carpenter | Stardew: each farmhand has a cabin | the host's house only; farmhands have no house of their own | Gap (decision): where does the farmhand sleep and keep things? |
| Wallpaper, flooring, decor | | host's house | host only | OK `decor_guest_refused` |
| Upper floors | | shared | yes | OK `sync_upper_floor` |

## Animals

| Mechanic | Solo | Multiplayer rule | Mod | Status, proof |
| --- | --- | --- | --- | --- |
| Petting, feeding, hearts | daily care | shared | care state and heart points shared | OK `animals_care` |
| Products (eggs, milk, wool) | laid overnight onto the floor of the coop or barn (`grid.lost_items`) | whoever collects | the floor list lives only in the host's game; it becomes shared items when the host walks in | **Gap**, `animal_products` fails: a farmhand alone in the coop finds nothing, the host picks the egg up on entering. No duplicates |
| Adopting, selling | Hayden | Stardew: anyone | host only, the farmhand is told | OK `animal_menu_guest` |
| Daycare | move animals | shared | host decides | OK `daycare_guest_send`, `animal_move_race` |
| Breeding (treats, 4 days) | | shared | treat state is not in `an` | **Gap**, `breeding_farmhand`: the farmhand's treats are lost (`breeding_with` stays in their game); the same steps by the host start the egg on both (TODO 1f) |
| Animal Festival (Winter 10) | enter one small and one large animal; judged on hearts and coat | the animals are the host's, so both players enter from the same barn | not looked at | OK `animal_festival_entry`: both can enter the same animal of the host's and get the same prize tier (hearts reach the farmhand with the morning snapshot or each pet) |

## Town, progress and story

| Mechanic | Solo | Multiplayer rule | Mod | Status, proof |
| --- | --- | --- | --- | --- |
| Main story (seals, Caldarus, summit, ruins) | story scenes | Stardew: shared community center | host only; farmhands play without the story | Personal by decision (X50) |
| World unlocks (bridge, refinery, stairs, plaza, bell tower) | world mods | shared | the host's are sent to all, a farmhand's go to the host | OK `progress_unlock`, `progress_unlock_by_guest` |
| Mines door | story scene removes the door object | shared | the removal reaches the farmhand with the next morning's snapshot | OK `mines_door_shared` (the same day the farmhand's door is still there) |
| Saturday Market | opens after `repair_the_bridge_pt_2`; each game picks its stalls in its new day | shared, everyone shops | the bridge is a world unlock, so the farmhand's market check passes too | OK `farmhand_unlocks` (same 4 stalls on both) |
| Deep Woods, Summit stairs | `destroy_vines_eastern_road`, `repair_the_summit_stairs` | shared | world unlocks | OK `farmhand_unlocks` |
| **Unlocks that are only the player's own scenes**: essence (`the_unusual_tree_pt_2`), Caldarus' statue and perks (same scene), "mines opened" (`unlocking_the_mines_pt_2`: request board entries, a letter), Lost and Found (`lost_and_found`), the tablets | `seen_cutscene` | Stardew: unlocks are world-wide | not shared: they are no world mod | **Gap**, `farmhand_unlocks` fails on essence, statue, mines, lost_found: a farmhand gets no essence, cannot use the statue, sees fewer requests |
| Town rank (renown) | museum, shipping, quests raise it; gates Crown requests and rewards | Mistria has no Stardew equivalent | personal: a farmhand starts at rank 0 | Gap (decision): her rank-gated things (Crown requests, rank rewards) start from zero |
| Request board | daily requests | Stardew: shared board, first to accept | each player's own board; many entries need `opened_mines` | Personal; untested for a farmhand |
| Story and heart quests | letters | personal | personal | Personal |
| Museum | donate, sets give rewards | shared collection | shared; set reward to everyone online | OK `progress_museum`, `progress_museum_reward`, `progress_museum_offline` |
| Deepest mine floor, elevator | | shared | shared | OK `progress_mine_depth` |
| Legendary fish (once per save) | | | not looked at | OK `legendary_fish_personal`: each player's own (`ARI.legendary_fish_caught`); the farmhand's catch is kept and does not use up the host's |

## Mines

| Mechanic | Solo | Multiplayer rule | Mod | Status, proof |
| --- | --- | --- | --- | --- |
| Floors, ladders | random layout | Stardew: shared floors | off by default: each player their own floor; with Shared mines the same layout | OK `mine_same_floor`, `mine_different_floors` |
| Rocks | break for ore | shared on a shared floor | yes | OK `mine_rock_shared` |
| Monsters, their drops | | Stardew: shared | each player's own | Gap (known, README) |
| Treasure rooms, chests, ritual chamber (one a day) | a player's own perk (Treasure Hunter, Lost to History) swaps one floor of their run for the room, under the same floor number | each player's own | shared mines sync by floor number only | **Gap**, `mine_treasure_room`: what the farmhand breaks in their treasure room disappears from the host's real floor of that number (TODO 1e) |
| Elevator, teleport chalice | | | personal | OK for the elevator: it lists floors from the deepest floor reached, which is shared (`progress_mine_depth`); the chalice is an item in the player's own inventory |

## People

| Mechanic | Solo | Multiplayer rule | Mod | Status, proof |
| --- | --- | --- | --- | --- |
| Friendship, gifts (one a day each) | hearts | personal | personal | Personal |
| Heart events | at 2/4/6/8/10 hearts | personal | play for the player who triggers them | OK `progress_heart_event_personal` |
| Dating (weekend dates) | scenes | personal | scenes freeze only that player | OK `date_farmhand`: the farmhand's date plays, raises their hearts and history only; the host plays on |
| Marriage, wedding day | spouse moves into the farmhouse; townsfolk care for the farm that day | Stardew: each player can marry, spouse in their cabin | **not looked at**: the spouse would move into the host's house; the wedding day's farm care runs in the marrying player's game | OK `child_farmhand` (the wedding plays from code to its end: married to Juniper, the farmhand's day ends, one night for both) and the playtest tool; the "Waiting for the host's morning" popup sits on top of it (TODO 1g). Proposing takes everyone's engagement rings (`proposal_ring`, TODO 1h) |
| Children | two weeks after the wedding | personal | not looked at | OK `child_farmhand` (manual, ~9 min): a real wedding, then the stork scene to its end (naming, the baby tutorial); spouse and child are the farmhand's only, both games keep one calendar; the morning popup of TODO 1g shows at both |
| NPC movement | schedules | each game simulates its own | each game its own | Known (README): NPCs can stand in different places |
| Festivals | see the next section | | | |
| Mail | letters each morning | personal | personal | Personal |

## Festivals and weekly events

Dates from `fiddle/festivals.toml` and the wiki. Each game runs the festival
in its own copy of town; the clock stays the session's.

| Mechanic | Solo | Multiplayer rule | Mod | Status, proof |
| --- | --- | --- | --- | --- |
| Spring Festival (Spring 17; intro Spring 14) | collect Breath of Spring before the day, Celine ranks the amount; stalls (Nora and Holt, Adeline and Elsie, Maple) | Stardew: one shared event, each player's own score | the collecting quest and the ranking are each player's; stalls are the game's own in each game | Morning OK `festival_morning`; announcement OK `festival_quests` (both get the Breath of Spring quest); ranking OK `festival_ranking` (first place for the farmhand, third for the host, each in their own game)  |
| Shooting Star Festival (Summer 28) | brooch in the morning; invite a datable person (4 hearts); at night a scene on the summit, then **the day ends** | everyone's day ends together | the scene ends the day in that player's game only; the night code holds the summary until all are ready | OK `night_festival_scene` (farmhand watches the stars and waits, host plays on, one night for both) |
| Harvest Festival (Fall 10; announced Fall 7) | gather Queen Berries, Reina ranks them; stalls; dance with a partner (4 hearts) | each player's own score and partner | personal | Announcement OK `festival_quests` (both get the Queen Berry quest); ranking OK `festival_ranking` (each player gets the placement for their own score)  |
| Animal Festival (Winter 10; announced Winter 7) | enter one small and one large animal, prizes are cosmetics and decor | the host's animals, each player may enter | not looked at; the prize and the entry are personal | OK `animal_festival_entry` (entry and judging score), `animal_festival_scene` (the judging scene plays to its end in both games, the day stays) |
| Festival setup days, no wedding on them (1.0.3) | | | | Personal (follows the calendar) |
| Saturday Market | Saturdays after `repair_the_bridge_pt_2`; stalls chosen in `SATURDAY_MARKET.on_new_day` | shared | each game decides from its own player's requirement, which the shared bridge unlock passes | OK `farmhand_unlocks` |
| Friday night at the Inn | townsfolk gather at the Inn | shared | each game its own | OK `friday_inn`: the same townsfolk at the Inn in both games (every townsperson in the same place) |
| Dates (Saturday and Sunday; inn meal, Deep Woods picnic, beach, park, gem cutting, bathhouse) | scenes with the partner | personal | the scene freezes only that player | OK `date_farmhand` (park date) |
| Birthdays | gifts count double | personal | personal | Personal |

## Shops and money

| Mechanic | Solo | Multiplayer rule | Mod | Status, proof |
| --- | --- | --- | --- | --- |
| Buying (General Store, Blacksmith, Carpenter, Hayden, Clinic, Inn, Tackle shop, Balor's Wagon, market and festival stalls; 17 stores in `stores.toml`) | gold for items | Stardew: shared stock | gold goes through the wallet; the daily random stock is seeded by the farm's id + day (`Stores.gml:132`), which a farmhand shares; entries with requirements (rank, story) are checked per player | OK `shop_stock_same` (6 stores, same items on day 1); with different progress the farmhand sees only what their own requirements allow |
| "One a day" items (recipes, rare stock) | `item_was_purchased_today` reads the player's own purchase list | Stardew: one for the farm | each player can buy one | Personal (differs from Stardew) |
| Tool upgrades at the Blacksmith | tool away for days | personal | personal | Personal |
| Selling to shops, shipping bin | | | wallet | OK `money_bin_split` |

## Skills and the player

| Mechanic | Solo | Multiplayer rule | Mod | Status, proof |
| --- | --- | --- | --- | --- |
| Skills, XP, perks (Caldarus' statue) | | personal | personal | Personal |
| Inventory, tools, tool upgrades | | personal | personal | Personal |
| Crafting, cooking | from the bag and every chest | personal recipes, shared chests | yes | OK `craft_from_chest` |
| Spells, mana | | personal | personal; rain shared | OK `rain_spell_local` |
| Fishing, bug catching, foraging | | personal catches, shared forage | catches personal; forage is grid objects | Forage OK `town_after_night` (same forage in town, beach and roads) and `live_changes` (picked forage is gone for all); catches go to the player's own inventory |
| Archaeology: dig spots, artifacts | dig spots appear in the new day; artifacts go to the museum | shared spots, shared museum | spots are grid objects (the host's new day), donations shared | Dig spots OK `town_after_night`; donations OK `progress_museum` |
| Bathhouse | restores stamina | personal | personal | Personal |
| Achievements, almanac | Steam / the player's | personal | personal | Personal |
| Town farm plots (`NpcFarming.gml`) | townsfolk crops grow each new day | shared | the host's new day; farmhands get town grids in the snapshot | OK `town_after_night` (the town grid is the same after two nights) |
| Pet | arrives in the story | Stardew: the host's pet | the host's pet; farmhands have none, others' pets are not drawn | Gap (known, README) |
| Horse / mount (horse statue; Mistmare, giant chicken) | personal | personal | not drawn for the others | Gap (known, README) |
| Gold | | separate or shared wallet | host's ledger | OK `wallet_*` scenarios (13) |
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
| Story guests (Wiscar, Wynne, Darren, Linnet, the great bird: `fiddle/cameos`) | only in story scenes | follows the story | Host only (story) |
| Chicken statue rolls (gold animal statue scrolls) | rolled when used | the item goes to whoever uses it | Personal |
| Lost and found (items left behind) | player | personal; the box only opens after the player's own `lost_and_found` scene | Gap: a farmhand's box never opens (`farmhand_unlocks`) |
| Gossip (once a day) | player | personal | Personal |
| Bell sound, ocarina songs (`song_unlocks`) | player | personal | Personal |
| Almanac, achievements, tutorials seen | player / the platform | personal | Personal |
| Cosmetics, presets, animal and pet skins | player | personal | Personal |
| Infusions (item upgrades) | on the item | travels with the item | Personal |
| Essence stones, teleport chalice | items | personal | Personal |
| Crown requests (`crown_cooldown`, rank 40) | player | personal; needs the player's own rank | Gap (follows town rank, see above) |
| Tali's and Stillwell's challenges | quests | personal | Personal |
| Mine treasure, ritual and arena rooms seen today | player | personal: each player with the perk gets their own room | OK as designed (perk-based, per player); see the treasure room gap above |
| Legendary fish caught (`legendary_fish_caught`) | player | personal: each player can catch each legendary fish once | Personal (differs from "once per save"); OK `legendary_fish_personal` |
| Secret areas: Narrows cave, beach, tower (`secret_*`) | player flag + world unlock | the opening is shared as a world unlock | OK `secret_caves_shared` (Narrows and beach caves open for the farmhand) |
| Seals (offerings in `SEAL_INVENTORIES`) | world | not sent; tied to story quests | Host only (story) |
| Summit, shooting stars | world unlock (`unlocked_summit`) + scene | the stairs are a world unlock; shooting stars are only drawn | OK `night_festival_scene` (a farmhand at the Shooting Star festival) |
| Fish trap haul (`fish_trap_rarity`, `fish_trap_timestamp`) | world | not sent: each game has its own trap | **Gap**, `fish_trap_once`: the host's baited trap is empty for the farmhand, so both can bait and collect (two hauls a day) (TODO 1c) |
| Apiaries, terrariums, trellis crops | farm objects | shared like machines | OK `apiary_shared` (apiary, terrarium); trellis crops untested |
| Things growing back (grass, debris) | the host's new day | shared | OK `town_after_night`, `host_new_day` |
| Mist sight (`active_mist_sight`), props | world | not sent | OK `mist_sight_personal`: a perk; each player with it gets their own spot |
| Pet (`pet` in the world part) | world | the host's pet; farmhands have none | Gap (known) |
| Mount | player | personal, not drawn for others | Gap (known) |
| Dates, date history, festival date partner | player | personal | OK `date_farmhand` (history personal); festival dance partner not played |
| Wedding, proposal, children (`wedding_date`, `children`) | player | personal, but the spouse and children live in the host's house | Wedding plays for a farmhand (see People, TODO 1g); children and proposal untested |
| Daily "used today" flags (`used_object_today`, `has_left_house_today`) | player | personal | Personal |

Not mechanics, left out: the "hound" file (a map helper for the game's own
code), lights, shadows, camera, fonts, footsteps.

## What to do next, in order

The work items live in [TODO.md](../TODO.md); this is the reasoning.

Things a normal week of playing together will hit first:

1. **A farmhand's own-scene unlocks** (essence, Caldarus' statue and perks,
   "mines opened" requests, Lost and Found, the tablets). `farmhand_unlocks`
   shows them missing. Fix by giving farmhands the host's `seen_cutscene`
   entries for requirements that only open things, the way world unlocks are
   shared now (the market, Deep Woods and Summit already work that way).
2. **Where the farmhand sleeps.** Decide (Stardew: cabins). Today the
   farmhand uses the host's house.
3. **Town rank.** Decide: keep it personal (her rank starts at 0), or share
   it like the museum.
4. **Items left in empty rooms** (`lost_items`): eggs and milk, pet gifts,
   quest rewards. Only the host's game has them (`animal_products`).
   Machines collected by the farmhand: add a scenario.
5. **Festival events themselves** (the Spring and Harvest rankings, the
   Animal Festival entry with the host's animals): mornings and the
   Shooting Star night work (`festival_morning`, `night_festival_scene`).
6. **Marriage of a farmhand**: look at it before anyone gets that far (needs
   10 hearts and mine floor 100, so it is weeks of play away).
7. Then: breeding treats, legendary fish, mine treasure chests, dating, a
   new year.

The best proof is still a real evening of play: one week of in-game days on
two computers, with the bug report (F9) after anything odd.
