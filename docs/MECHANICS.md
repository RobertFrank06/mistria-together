# Fields of Mistria mechanics in multiplayer

Every system of the game, what should happen when two or more people play one
farm, what the mod does, and the proof. Written 2026-12-09 for 1.6.2.

How this was made, so you know how far to trust it:

- **The game's own scripts** (game v1.0.8, `assets.bak.zip`): the 47 menus
  the game opens (`Menu.*`), every step of `new_day()`, the save sections,
  `fiddle/requirements.toml`, `world_mod.toml`, `cutscenes.toml`,
  `letters.toml`, `quests/request_board.toml`.
- **The wiki** (fieldsofmistria.wiki.gg, pages Day Cycle, Seasons, Mines,
  Ranching, Town Rank, Marriage, Friendship, Calendar Events, Saturday Market,
  Weather, Magic Spells, Quests, Carpenter, Museum, Fishing). Fields of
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
| Seasons, new year | day 28 ends a season | shared | follows the calendar | Untested (no scenario crosses a season) |

## Farm

| Mechanic | Solo | Multiplayer rule | Mod | Status, proof |
| --- | --- | --- | --- | --- |
| Tilling, watering, planting, harvesting | grid changes | shared live | changes go through the host | OK `live_changes`, `live_conflict` |
| Two players on one crop at once | - | one wins | the host's order wins; both may get the item | Known, accepted (README) |
| Trees, rocks, debris | grid objects | shared | yes | OK `live_changes` |
| Placing objects, fences, machines | grid objects | shared | yes, retried when someone stands on the spot | OK `live_place_refused` |
| Chests | storage | shared, one player at a time | chest lock | OK `chest_lock`, `chest_change_far_room` |
| Shipping bin | sold overnight | shared bin, value split or pooled | yes | OK `money_bin_split`, `money_empty_bin` |
| Machines / processors (keg-like, furnace) | put in, wait, collect | shared, whoever collects gets it | synced as farm objects | Untested |
| Dropped items | on the ground | one player picks up | host decides | OK `items_pickup_once`, `items_no_duplicate` |
| Rugs, paths | own layer | shared | yes | OK `live_rugs` |
| Farm expansion | Carpenter, 40,000t | host's | in the world | Untested |

## Buildings and the house

| Mechanic | Solo | Multiplayer rule | Mod | Status, proof |
| --- | --- | --- | --- | --- |
| Coops, barns, greenhouse | blueprint, fill the box, Build | shared; Stardew lets anyone build | only the host finishes; a farmhand's Build asks the host | OK `building_guest_build`, `building_guest_build_refused` |
| Removing, renaming a building | | host | host only, the farmhand is told | OK `building_host_remove`, `building_sign_guest` |
| House upgrades (4 tiers) | Carpenter | Stardew: each farmhand has a cabin | the host's house only; farmhands have no house of their own | Gap (decision): where does the farmhand sleep and keep things? |
| Wallpaper, flooring, decor | | host's house | host only | OK `decor_guest_refused` |
| Upper floors | | shared | yes | OK `sync_upper_floor` |

## Animals

| Mechanic | Solo | Multiplayer rule | Mod | Status, proof |
| --- | --- | --- | --- | --- |
| Petting, feeding, hearts | daily care | shared | care state and heart points shared | OK `animals_care` |
| Products (eggs, milk, wool) | grow with hearts | whoever collects | farm objects | Untested |
| Adopting, selling | Hayden | Stardew: anyone | host only, the farmhand is told | OK `animal_menu_guest` |
| Daycare | move animals | shared | host decides | OK `daycare_guest_send`, `animal_move_race` |
| Breeding (treats, 4 days) | | shared | treat state is not in `an` | Gap (probably): a farmhand's treat may not count |
| Animal festival (Winter 10) | | | | Not implemented in the game itself |

## Town, progress and story

| Mechanic | Solo | Multiplayer rule | Mod | Status, proof |
| --- | --- | --- | --- | --- |
| Main story (seals, Caldarus, summit, ruins) | story scenes | Stardew: shared community center | host only; farmhands play without the story | Personal by decision (X50) |
| World unlocks (bridge, refinery, stairs, plaza, bell tower) | world mods | shared | the host's are sent to all, a farmhand's go to the host | OK `progress_unlock`, `progress_unlock_by_guest` |
| Mines door | story scene removes the door object | shared | the removal is a world change | Untested for a farmhand walking in |
| **Saturday Market** | opens after `repair_the_bridge_pt_2`, a scene **the player** saw | shared, everyone shops | the stalls are not sent; the farmhand never saw the scene | **Gap (likely)**: a farmhand finds no market on Saturdays |
| **Requirements on your own scenes**: essence collecting, dragon shrine, refining, water tablet | `seen_cutscene` | Stardew: unlocks are world-wide | only world mods are re-fulfilled | **Gap (likely)**: a farmhand may not use the dragon shrine or collect essence |
| Town rank (renown) | museum, shipping, quests raise it; gates Crown requests and rewards | Mistria has no Stardew equivalent | personal: a farmhand starts at rank 0 | Gap (decision): her rank-gated things (Crown requests, rank rewards) start from zero |
| Request board | daily requests | Stardew: shared board, first to accept | each player's own board; many entries need `opened_mines` | Personal; untested for a farmhand |
| Story and heart quests | letters | personal | personal | Personal |
| Museum | donate, sets give rewards | shared collection | shared; set reward to everyone online | OK `progress_museum`, `progress_museum_reward`, `progress_museum_offline` |
| Deepest mine floor, elevator | | shared | shared | OK `progress_mine_depth` |
| Legendary fish (once per save) | | | not looked at | Untested |

## Mines

| Mechanic | Solo | Multiplayer rule | Mod | Status, proof |
| --- | --- | --- | --- | --- |
| Floors, ladders | random layout | Stardew: shared floors | off by default: each player their own floor; with Shared mines the same layout | OK `mine_same_floor`, `mine_different_floors` |
| Rocks | break for ore | shared on a shared floor | yes | OK `mine_rock_shared` |
| Monsters, their drops | | Stardew: shared | each player's own | Gap (known, README) |
| Treasure rooms, chests, ritual chamber (one a day) | | | each player's own | Untested; a chest may be opened by both |
| Elevator, teleport chalice | | | personal | Untested |

## People

| Mechanic | Solo | Multiplayer rule | Mod | Status, proof |
| --- | --- | --- | --- | --- |
| Friendship, gifts (one a day each) | hearts | personal | personal | Personal |
| Heart events | at 2/4/6/8/10 hearts | personal | play for the player who triggers them | OK `progress_heart_event_personal` |
| Dating (weekend dates) | scenes | personal | scenes freeze only that player | Untested |
| Marriage, wedding day | spouse moves into the farmhouse; townsfolk care for the farm that day | Stardew: each player can marry, spouse in their cabin | **not looked at**: the spouse would move into the host's house; the wedding day's farm care runs in the marrying player's game | **Gap (likely)** for a farmhand marrying |
| Children | two weeks after the wedding | personal | not looked at | Untested |
| NPC movement | schedules | each game simulates its own | each game its own | Known (README): NPCs can stand in different places |
| Festivals (Spring 17, Summer 28, Fall 10) | quest, then an event in town | Stardew: everyone joins one event | each player sees the festival in their own game; its quest is personal | Untested |
| Friday night at the Inn | | | own game | Untested |
| Mail | letters each morning | personal | personal | Personal |

## Skills and the player

| Mechanic | Solo | Multiplayer rule | Mod | Status, proof |
| --- | --- | --- | --- | --- |
| Skills, XP, perks (Caldarus' statue) | | personal | personal | Personal |
| Inventory, tools, tool upgrades | | personal | personal | Personal |
| Crafting, cooking | from the bag and every chest | personal recipes, shared chests | yes | OK `craft_from_chest` |
| Spells, mana | | personal | personal; rain shared | OK `rain_spell_local` |
| Fishing, bug catching, foraging | | personal catches, shared forage | catches personal; forage is grid objects | Untested |
| Pet | arrives in the story | Stardew: the host's pet | the host's pet; farmhands have none, others' pets are not drawn | Gap (known, README) |
| Horse / mount | horse statue | personal | not drawn for the others | Gap (known, README) |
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
| Chicken statue rolls (gold animal statue scrolls) | rolled when used | the item goes to whoever uses it | Personal |
| Lost and found (items left behind) | player | personal; the host's list of dropped items covers items on the ground | Personal |
| Gossip (once a day) | player | personal | Personal |
| Bell sound, ocarina songs (`song_unlocks`) | player | personal | Personal |
| Almanac, achievements, tutorials seen | player / the platform | personal | Personal |
| Cosmetics, presets, animal and pet skins | player | personal | Personal |
| Infusions (item upgrades) | on the item | travels with the item | Personal |
| Essence stones, teleport chalice | items | personal | Personal |
| Crown requests (`crown_cooldown`, rank 40) | player | personal; needs the player's own rank | Gap (follows town rank, see above) |
| Tali's and Stillwell's challenges | quests | personal | Personal |
| Mine treasure, ritual and arena rooms seen today | player | personal: each player can get each room's reward | Untested; Stardew would share it |
| Legendary fish caught (`legendary_fish_caught`) | player | personal: each player can catch each legendary fish once | Personal (differs from "once per save") |
| Secret areas: Narrows cave, beach, tower (`secret_*`) | player flag + world unlock | the opening is shared as a world unlock | Untested |
| Seals (offerings in `SEAL_INVENTORIES`) | world | not sent; tied to story quests | Host only (story) |
| Summit, shooting stars | world unlock (`unlocked_summit`) + scene | the stairs are a world unlock; shooting stars are only drawn | Untested: a farmhand at the Shooting Star festival |
| Fish trap haul (`fish_trap_rarity`, `fish_trap_timestamp`) | world | not sent; the trap is a farm object | Untested: who gets the haul, and is it rolled twice |
| Apiaries, terrariums, trellis crops | farm objects | shared like machines | Untested |
| Things growing back (grass, debris) | the host's new day | shared | Untested (part of `host_new_day`) |
| Mist sight (`active_mist_sight`), props | world | not sent | Untested; probably cosmetic |
| Pet (`pet` in the world part) | world | the host's pet; farmhands have none | Gap (known) |
| Mount | player | personal, not drawn for others | Gap (known) |
| Dates, date history, festival date partner | player | personal | Untested |
| Wedding, proposal, children (`wedding_date`, `children`) | player | personal, but the spouse and children live in the host's house | Gap (likely), see People |
| Daily "used today" flags (`used_object_today`, `has_left_house_today`) | player | personal | Personal |

Not mechanics, left out: the "hound" file (a map helper for the game's own
code), lights, shadows, camera, fonts, footsteps.

## What to do next, in order

The work items live in [TODO.md](../TODO.md); this is the reasoning.

Things a normal week of playing together will hit first:

1. **Saturday Market for a farmhand.** Test: host who repaired the bridge,
   farmhand joins on a Saturday, walks to the plaza. If the stalls are empty
   (expected), fix by giving farmhands the host's `seen_cutscene` entries for
   requirements that only open things (market, shrine, essence, refining),
   the way world mods are shared now.
2. **Dragon shrine and essence for a farmhand.** Same cause, same fix.
3. **Where the farmhand sleeps.** Decide (Stardew: cabins). Today the
   farmhand uses the host's house.
4. **Town rank.** Decide: keep it personal (her rank starts at 0), or share
   it like the museum.
5. **Machines and animal products** collected by the farmhand: add a scenario.
6. **A season change** with two players: add a scenario.
7. **Festival day** with two players: check that both can attend and that the
   day ends together.
8. **Marriage of a farmhand**: look at it before anyone gets that far (needs
   10 hearts and mine floor 100, so it is weeks of play away).
9. Then: breeding treats, legendary fish, mine treasure chests, dating.

The best proof is still a real evening of play: one week of in-game days on
two computers, with the bug report (F9) after anything odd.
