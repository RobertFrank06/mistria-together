# Mistria Together Design

This document holds the stable decisions: what Mistria Together is, why, and the
constraints every change must respect. It does not track progress. Technical notes (GML rules,
verified game facts, the message reference) are in [AGENTS.md](AGENTS.md); open
work is in [TODO.md](TODO.md), the state of each game system in
[docs/MECHANICS.md](docs/MECHANICS.md). What players can use today is in
[README.md](README.md).

## 1. Purpose

Mistria Together brings Stardew Valley's co-op model to Fields of Mistria: two
or more players on one persistent farm, with a host who owns the world,
farmhands who own their characters, and a day that only moves forward when the
group agrees.

Stardew is the reference for the rules, not for every detail. Where Mistria
works differently (its story scenes, its overnight summary, its magic, its
mines) the rule is restated here in Mistria's terms.

### Non-goals

- Public matchmaking, lobbies, or dedicated servers that run without a player.
- Merging two existing saves, or moving a farm from one host to another.
- Verified identity. Player and friend names are labels. A Steam account is
  used to reach a friend (section 14), not to decide who owns a farmhand.
- Transport encryption. Players are told to use a trusted network or VPN.
- Discovery across VPNs or the internet.
- Player-versus-player combat.

## 2. Roles and ownership

- **Host.** The player whose save is the farm. Only the host's game writes the
  farm to disk. The farm is playable in co-op only while the host has it
  loaded and is hosting; the host can also play it alone.
- **Farmhand.** Any other player. A farmhand's character is a dedicated save
  file on the farmhand's own computer, one per co-op farm they have joined. It
  is created by the Join flow, never by hand, and it is never one of the
  player's solo saves.
- A farmhand save holds that player's character plus the last copy of the
  host's world they received. It cannot be played without its host: loading it
  outside a session with that farm returns the player to the title screen.
- A player's solo saves are never modified by the mod. Joining a farm while a
  solo save is loaded is refused.
- There is no limit on the number of players: the host's computer and upload speed
  decide (technically 253, a player's number is one byte). Everyone must run the same version of
  the mod and companion.
- **Host authority.** The host's save is the only record of shared state: the
  world, the calendar, the wallet ledger (section 6), and settings such as the
  wallet mode and shared mines. The host decides night start, chest
  locks and item claims. Changes other players make to shared state are
  applied by the host and passed on; when two changes conflict, the host's
  order wins. The loser keeps what its game took for the change (a seed, an
  item put in a machine) but not the change itself: two players on the same
  object within one round trip are rare, and giving the cost back is not worth
  the code (X60, accepted). What fell out of it in the loser's game is taken
  away again: one tree gives its wood once.
- **Host identity.** The host's save tag holds a secret key made once. The host
  sends it with its hello; a farmhand keeps the first one it sees in its own
  tag and leaves a host that shows another (a stranger who hosts the farm's id
  on a relay cannot take the farmhands over). An older host sends none and is
  accepted (X44).
- **Farmhand identity.** Every farmhand gets a permanent random id when it is
  created, kept in its save tag. The host keys everything it stores per
  farmhand (gold, the roster of the farm's farmhands) by that id, never by the
  connection's player number, which changes every session.
- One farmhand is played by one game at a time: a second copy of the same
  farmhand save is refused while the first is connected. The same running game
  reconnecting is not a second copy.
- A farmhand is only played while joined. If the host goes away, the farmhand
  is told that nothing is being saved and is offered the way back to the
  title screen.
- The companion only carries messages and files. It makes no game decisions.

## 3. Shared and personal

"Shared" means there is one truth, held by the host, that every player sees
and can change. "Personal" means each player has their own and nobody else's
game touches it. When in doubt: story progress and everything of the world is
shared (maintainer, 2026-12-29).

| Shared (host-owned world) | Personal (each character) |
| --- | --- |
| Every location's grid: soil, crops, trees, rocks, forage, furniture, placed objects | Inventory, equipment, tools |
| Buildings and their interiors | Gold, only if the host chose separate money (recorded in the host's ledger, section 6) |
| Farm animals and their care state (fed, petted, produce, let out or in) | Essence, mana |
| Chest contents and the shipping bin | Skills, experience, perks, spells, recipes |
| Calendar, clock, weather and forecast | Relationships with townspeople, marriage, children |
| Farm expansion and the host's house upgrades, the beach fish trap | Heart quests, festivals, the fishing and bug challenges |
| Museum collection | Mail, cosmetics, mount, pet |
| Deepest mine floor reached | Heart events seen, dates, weddings |
| World and area unlocks (bridges, repaired places, opened regions) | Health and stamina |
| Gold, by default; the mines' floors, by default | Town rank, in farms that chose it before 1.7 |
| Town rank (renown), by default | |
| The main story and what was offered at the seals; the story's, the town's and the request board's quests | |
| Where the villagers and the mines' monsters stand | |

Rules that follow from the table:

- Whoever performs an action gets its personal result: experience, the item in
  hand, the relationship point.
- A reward for shared progress (for example a museum set) is given to every
  player who was online when it was earned, each in their own inventory or
  mail.
- Two players can marry each other as one marries somebody of the town
  (maintainer's decision, 2026-12-27): propose (a flower is enough, the game's ring
  comes very late), pick the day in the calendar, play the wedding together, have
  up to two children. The host keeps the couples and their children with the farm.
  A player has one partner: a player or someone from the town. The children are
  never in the game's own save, which cannot load a child without a spouse of the
  town. Players in bed lie in it, two beside each other.
- Everyone lives in the host's house: farmhands get no cabin of their own, and a farmhand's spouse and children move into the host's house (maintainer's decision, 2026-12-10).
- Buildings belong to the host's save: only the host finishes, removes or renames one. Anyone upgrades the house (maintainer, 2026-12-31). Anyone buys and sells animals and changes wallpaper and flooring (maintainer, 2026-12-27): a guest's change goes to the host, which passes it on; an animal bought for a coop that has just filled up is given back with its price. A farmhand who tries is told so and loses nothing. A guest can still place a blueprint and fill its box, which sync like other objects; a guest's "Build" asks the host, which finishes it (X46, X47, X52, X54, X55).
- What lies on the ground is everybody's, whoever threw, dug or shook it out: one player picks it up, the host decides who. What appears at a player's own feet (a catch, what did not fit in the bag) is theirs for 3 seconds first.
- The animals walk the same way for everyone: in each place the game of one player there moves them, the others follow (`am`). An animal in somebody's arms is not also on the ground.
- The daycare is shared like the animals: anyone may send an animal there or take it back, and the move is replayed on every game (`dc`, X43). The host decides when two moves of one animal cross: a guest's move counts only if the host still has the animal where the guest had it (Y2).
- World and area unlocks follow the farm: the host's are sent to everyone, and one a guest makes goes to the host (X36), which tells the rest. The host trusts a guest's list as it trusts its other changes. The two areas that hang on a romance heart event (the Dragonsworn Glade, Balor's room) are the exception: they open for a farmhand only when it has seen the scene itself (X51).
  A farmhand starts
  without the prologue and sees the world as the host has opened it.
  The opening and the pet's scenes stay the host's.
- **The story is played together** (maintainer, 2026-12-27; replaces X50). A story
  scene plays for the players in the place where it starts, each with their own
  character, and each may skip it. Everyone else only gets its result (what it
  unlocks, the quests it starts), wherever they are (maintainer, 2026-12-31). The list of scenes is fixed in the mod (`mt_story_scenes`).
- **Quests of the story, the town and the request board have one progress.** What
  one player starts, moves on or finishes counts for all. Items asked for are
  taken from who hands them in. The reward's items go to the players who were there,
  as a boss's loot in Terraria; gold and renown count once where they are shared.
- **Nobody gets stuck for want of an item.** An item the story needs (a key, a tool)
  goes to every player of the farm; one who is offline gets it on coming back.
  All other loot is for whoever picks it up (maintainer, 2026-12-31).
- **The request board.** The board is the host's.
- Experience and coat colours that shared animals give overnight go to every player
  online that night (maintainer, 2026-12-31).
- A newcomer takes over where the farm is: old scenes count as seen (with the
  spell one teaches), quests stand where they stand, without the old rewards. Only the
  tools those scenes and quests hand out, and the seeds of the first day, it gets as well.
  Skills start at zero, and good gear comes from friends.
- **Villagers** follow the host's schedules in every game, and do what they do there (which
  shelf they look at, where they sit): the same spot, give or take a few steps on the way.
  A player's own spouse is theirs.
- Town rank follows the farm like other progress (maintainer's decision,
  2026-12-10). Farms that chose **separate** ranks before 1.7 keep them until the
  host presses the button (it shows only there); separate is each player's own rank,
  as in solo.
  Shared: the farm has one rank, held by the host. Each night a farmhand
  reports the renown its game gave it that day apart from the shipping bin
  (museum donations, quests); the host adds it to its own in the morning and
  sends the total. The bin's renown is already counted once in every game,
  since every game sells the same bin. A player below the total is raised to
  it with the game's own rank-up, so the rank rewards (in that player's renown
  chest) and the rank quests come as in solo. The rank belongs to the farm:
  a farmhand who joins with a higher rank does not raise the farm (renown
  from earlier separate-rank days stays that player's own). A rank is never
  lowered (maintainer, 2026-12-11).
- Items change hands by being dropped or put in a chest. There is no trade
  window.
- A proposal removes the proposer's own engagement rings only (the game
  removes every ring in the world); rings in shared chests stay, since they
  may be another player's.
- At the Spring and Harvest Festivals the flowers or berries in shared chests
  count for every player's score and stay in the chests; each player's own bag is
  handed in as in a solo game.

## 4. Time

- There is one session clock. The host's game owns it and every player's game
  follows it.
- **The session clock never waits for one player.** Opening a menu, an
  inventory, a shop, a dialogue or a story scene freezes only that player's own
  game. When it closes, their game catches up to the session clock.
- Only when every player has a menu open does shared time stand still, until the first
  one closes it (maintainer, 2026-12-31). There is no pause button.
- Before the first farmhand joins, the host's game behaves exactly as in
  single player.
- A recipe with a duration moves the session clock for everyone, as in single player.
  Only the player who crafts sees the animation; it never interrupts the others
  (maintainer, 2026-12-31).
- Other actions that skip time in single player (scenes that jump the clock,
  oversleeping after passing out) do not move the session clock. The acting player
  gets the result without the skip.
- At 2:00 every player who is not already waiting for the night passes out. Whoever is
  in bed is safe, however long the others stay up.
  A player who is in a menu or scene at that moment passes out when it closes.
- Day length follows the host's setting.

## 5. Ending the day

- Going to bed means "I am ready for the night", not "start the night". The
  player lies down, sees who is ready and who is not, and can get up again.
- A player who runs out of health sees the game's scene at the clinic and then wakes up
  at home at once, the same day, with 75 % health and three quarters of the stamina they
  had left (not of the full bar: dying must never refill it). No gold or items are lost. The day goes on for everyone, and the clock does not jump. What
  spares a player the penalty alone does so here too (maintainer, 2026-12-31).
- A player is also ready when they pass out, or finish any scene that
  ends the day in single player. Such a player cannot get up again; they wait
  at their overnight summary.
- The night starts when every online player is ready. The host announces it.
- That is the default. The host can choose "most in bed" instead: when more than half of the players are
  ready, the others are told, and the night starts 20 seconds later for them too,
  as an ordinary night, without the costs of passing out. Their open menus close; a
  scene plays to its end first. If somebody gets up in between, it is called off.
  Each player then goes through their own overnight summary.
- The host's game runs the real day transition and saves. It then sends the
  new morning to every farmhand, whose games adopt it before they can act.
  A farmhand's own overnight simulation never decides what the world looks
  like in the morning.
- Until it has that morning, nothing a farmhand does changes the farm: its
  game reports no changes, and from the announced night to its own new day the
  host takes none.
- A player who disconnects stops counting toward readiness. A player who joins
  during the night waits for the morning.
- No player can advance the day alone while others are online, by any path. With two
  players "most" is both.
- The penalties and restorations of a night (stamina, health, passing-out
  costs) are personal and follow the single-player rules.

## 6. Money

This follows Stardew Valley: a farm has either separate or shared gold, and
all of it is recorded in the host's save.

- The host chooses the wallet mode: **shared** (default for a farm hosted for the first time) or **separate**.
  A change takes effect the next morning.
- The host's save holds the ledger: the wallet mode, the shared balance, and
  one balance per farmhand of the farm (keyed by farmhand id). A farmhand's
  own save is never the record of its gold: when a farmhand joins, its gold is
  set to what the host's ledger says.
  Each save file of a farm has its own: loading an older one brings back the
  wallet and gold of that save.
- Separate: each player has their own gold. A farmhand's earning and spending
  happen in its own game and are reported to the host's ledger. The shipping
  bin pays each player for what they put in (maintainer, 2026-12-31).
  A farmhand pays itself its share in its own morning; until it reports that,
  the host's ledger notes it as owed, so one that quits or crashes at the
  summary gets it when it comes back.
- Shared: the farm has one balance, held by the host. Every player's earnings,
  the shipping bin's too, and spending apply to it, and nobody can spend below zero.
- Switching from separate to shared adds the host's gold and every farmhand's
  ledger balance together, including farmhands who are offline. Switching
  from shared to separate splits the balance evenly between the host and
  every farmhand of the farm; an offline farmhand gets its share when it
  next joins.
- Leaving a session does not move gold.
- A farmhand's bag, what it wears, its lost items, letters and town rank points are
  kept with its gold in the host's save too, and the host's record counts when it
  joins. The farm and the bags therefore always belong to the same moment: after a
  crash or a host that quit without sleeping nothing is lost or doubled. Skills,
  hearts and quests of that day stay in the farmhand's own save and are lost with it,
  as in the game alone.
- Gold is never created or destroyed by synchronization: the same item is
  never paid for twice, and money is never moved by joining, leaving,
  switching or copying saves.

## 7. Players in the world

- Players see each other's character, appearance, animations, tools, held
  items and name.
- Players do not block each other's movement. Coming through a door onto somebody,
  the later one steps aside.
- A player in a story scene is hidden from the others until it ends.
- An item dropped on the ground is visible to everyone in that location. The
  first player to pick it up gets it; the host decides ties, so an item can
  never be picked up twice. Items the game leaves in a shared room nobody
  stands in (eggs and milk, pet gifts, drops of things that break there)
  are the same: the host tracks them, whoever enters first finds them, and
  the ones nobody took stay in their room overnight.
- A chest, and the shipping bin, can be open for one player at a time. Others
  are told who is using it.
- Machines, crops and farm animals are shared: whoever collects a product
  gets it.

## 8. Mines

- Players on the same mine floor share the same layout and see each other.
  Rocks and other breakable objects on a shared floor are shared.
- The deepest floor reached is shared.
- Floors are shared by default and no menu switches that off; the host's save tag can
  (`mines_own`), for tests and for trouble.
- Monsters are the same for everyone, stand in the same place, and a kill counts
  for all. One player's game thinks for each: the nearest player's, or whoever
  hit it last, so that is who it goes for. A player in a menu hands them on, so
  they do not stand still for the others. The other games move it along. Its
  drops lie there for everyone. What it throws is seen by everyone and hurts only
  whom it is after. A mimic belongs to whoever opened it. They are as strong as in
  single player, however many play.
- A treasure room or ritual room is a place of its own, for whoever is in it.

## 9. Not synchronized

Each game simulates these on its own from the shared clock and calendar, and
they may differ between players: townspeople's exact steps (where they go is
the host's), wild animals, and visual effects. The design accepts this; nothing may depend on
them matching.

## 10. Menus

The structure follows Terraria's multiplayer screens; the look stays
Mistria's own (backplates, buttons, fonts, input navigation). Long lists stay
navigable without leaving the screen.

**Title screen**

- **Multiplayer** sits in the normal title list, after **New Game**. It opens
  one Multiplayer screen with two tabs, **Join** and **Host**, and **Back** at
  the bottom.
- It is a window of a fixed size, as in Terraria: title on the edge, tabs, one
  scrolling list, and two buttons below. No page buttons, no settings, nothing a
  player does not need to get into a farm.
- **Join tab:** sections **Friends** (Steam friends who have a farm open),
  **Local** (farms on the local network) and, only when some are saved,
  **Servers** (name + address). The first two update live and say what they
  search for while empty; Friends says when Steam is not connected. A row shows
  who or which farm, how many play (Local), and a lock for a password. Below:
  **Back** and **Add server** (an address, joined once or saved).
- The relay is not in these menus: it is set in the settings file, and Host
  settings shows it only when set, to switch it off (section 14).
- Choosing a farm: a locked farm asks for its password then and there. Then
  the farmhand step: **Continue as <name>** for an existing farmhand of that
  farm, or **Create farmhand** (name, then the game's character creation).
  Unlike Terraria, the player is chosen after the farm, because a farmhand
  belongs to one farm.
- **Host tab:** the player's own farms (never farmhand saves), shown like the
  game's Load menu: farm, character, date. Choosing one opens
  **Host settings**: **Who can join** (Steam friends / invited only),
  **Password** (none / set), **Money** (shared / separate) and **Day ends** (all in
  bed / most in bed), with **Back** and **Play**. Play
  loads the farm and starts hosting. These settings are stored with that
  farm and prefilled next time. **New** starts the game's own New Game; that farm
  is hosted by itself as soon as the opening is over, as in Terraria.

**While playing**

- No permanent status in the corner, and no messages about what goes well: not that
  a farm is hosted, who came or left, or what was shared. A toast is only a friend's
  chat line, news of a couple, that the day is about to end, why something the player just tried does not work, or a
  lost connection; anything else that went wrong is a popup that says what to
  do (port in use, wrong password, host gone, world could not load).
- One page takes the place of another at once, without fading.
- Shown only when it matters: the ready list while someone waits in bed. Name tags above players.
- A **Multiplayer** button in the game's journal (the menu that Escape opens) opens
  a small panel: who is online (with ping), the last chat lines, **Say something**,
  **Settings**, and **Leave** / **Stop hosting** with a confirmation. The host also
  gets **Invite friends**, and can **Kick** a player (once) or **Ban** one (for good, kept
  with the farm, and the host can undo it) (maintainer, 2026-12-31). No key of its own.
- **Invite friends** lists all Steam friends, those in the game first, then online,
  then offline, and stays open for the next one.
- **Settings** in the panel: who can join, money, names above players, and the
  addresses for the backup way. Tuning values (movement smoothing, send rate,
  keep running unfocused) stay in the config file only.

**Everywhere**

- Escape does what the page's **Back**, **Close** or **Cancel** button does: one
  page back, also out of a text input.
- The title's buttons all fit on the screen, and Multiplayer appears with the others.
- Logs are never the player's work: they are kept by themselves after every game.

## 11. Technical constraints

- **No sockets in the game.** The game's scripts cannot open network
  connections. All networking lives in the Rust companion; the mod and the
  companion exchange files in the game's mod-data folder.
- **No engine edits.** The mod uses MMAPI hooks and may wrap methods on live
  engine structs. It never ships changed engine scripts and never depends on a
  hook that the installed MOMI catalog lacks.
- **Host authority.** Any conflict is resolved by the host's state. The
  morning snapshot, built with the game's own save serializer and applied with
  its own loader, is the daily repair for anything that drifted.
- **Same seeds.** A farmhand save uses the host farm's game identifier, so the
  game's seeded daily generation (forage, dig sites, shop stock, request
  board) matches on every machine.
- **Save safety.** A host's world is never written into a solo save. An
  existing backup is never overwritten. A farmhand save is only written while
  its game holds the host's current world.
- **Ownership before sync.** A system is only synchronized after its place in
  the save (world or character) has been verified in the game's code.
- **Performance.** Per-frame mod work stays well under one millisecond on the
  farm; anything heavier is spread over frames or tied to a rare event.
- **Failure is contained.** A mod error must never crash the game or corrupt
  a save; a lost connection returns players to a consistent single-player
  state.
- **Versions.** `companion/Cargo.toml`, `mod/mt/manifest.toml` and
  `MT_VERSION` share one release version. `MT_PROTO` changes only when
  game-to-game messages change, and the companion's wire version only when the
  companion-to-hub protocol changes. Mismatched players are refused with a
  clear message.

## 12. Testing

- Behaviour is specified by automated scenarios that run two or more real game
  instances against each other and fail loudly.
- The test suite exists before the feature it tests. A feature is done when
  its scenario passes, not when it has been tried by hand.
- Tests run only in the isolated rig: its own copy of the game and its own
  save folders. They never touch the player's install or saves.
- Companion behaviour is covered by tests that use real sockets and real
  files without a game.

## 13. Architecture

- `mod/mt` is the in-game GML mod: menus, remote players, snapshots, change
  detection, and the rules in sections 4 to 8.
- `companion` is the Rust program: session hub, connections, LAN discovery,
  file transfer, and the file bridge.
- The companion does what the in-game menu asks, and works only while the game
  runs. The game cannot start a program for a mod, so the system does: on Linux
  systemd watches a file the game writes, and nothing of ours runs without the
  game. Windows, macOS and Linux without systemd have no such watch that needs no
  administrator: a small process waits there and looks for the game once a second.
- Shared state flows from the host: snapshots replace a guest's world on join
  and every morning, and live changes go through the host (section 2). A
  snapshot a guest cannot apply ends that guest's session with a message;
  it is not retried forever.

## 14. Connections

Two ways for players, in this order, and the relay apart from them.

1. **Steam (the main way).** The host opens a farm and invites a friend, or the
   friend picks it in the Join tab or "Join Game" on the host's name, as in
   Terraria. Traffic goes through Valve's network: no port forwarding, no address
   to share, no server to run. It is spoken by the companion with the game's own
   Steam library, loaded at run time; nothing is put inside the game or in place
   of that library. It is a tunnel for hub connections, so the session code does
   not know about it. Only Steam friends are let in (or only invited ones, as the
   host chose), and only while a farm is open. A farm is hosted once: the hub on
   this computer, which Steam's tunnel and direct addresses both lead to. Whether a
   farm is open is asked between the friends' companions themselves; Steam's own
   status texts are only an extra, because they do not reach every friend. A farm
   for invited friends does not answer the others.
2. **Direct (the backup).** Farms on the local network and a hostname or address, on a home
   network, a VPN or a forwarded port. It must always work without Steam.

**Relay (optional, for servers).** The standalone session server, for a machine
that is always on or for players without Steam. Nobody needs it to play with
friends. It is kept as it is for later: it gets fixes but no new features, is not
in the menus, and the project runs no public relay.

All of them carry the same frames to the same hub, so the rules of a session never
depend on how a player got in.

- Local discovery uses local IPv4 UDP broadcasts. It does not cross VPNs.
- Saved servers are local entries: a label and a hostname or address.
- Direct and relay connections are not encrypted. The optional session password keeps
  strangers out; it does not protect traffic.
- A farm's password counts in every way in, a relay included. A relay that has a password of
  its own asks everyone for that one instead, so the two must then be equal.

## 15. Distribution

MOMI installs the extracted `mt/` directory with `manifest.toml` at its root.
Release bundles contain that directory, a convenience ZIP of it, the companion
and an installer for each operating system.

**Updates.** The installed companion looks for a newer release when a game starts,
downloads it (GitHub, HTTPS, the published SHA-256 must match) and installs it when
the game is closed: the game's archive cannot change under a running game. The game
is patched by MOMI's own command line program, of a version and checksum built into
the release. It is not done when the player has switched mods off in MOMI, because
that program installs all of them. The companion replaces itself last, so a failed
update changes nothing that runs; after three tries a release is left to the player.
`auto_update: false` turns it off.

With `mistria-together play %command%` in Steam's launch options the same happens
before the game starts, and an installation that is going on is waited for. Nothing
may keep the game from starting: the look for a release takes 5 seconds at most, each
download 60, and every failure ends in starting the game.

## 16. Decisions

| Date | Decision | Why |
| --- | --- | --- |
| 2026-11-10 | Networking in a separate companion, file bridge to the game | The game's scripting has no sockets |
| 2026-11-10 | World sync by snapshot plus change detection, not per-action hooks | Carries everything the save format carries; no hook covers every tile change |
| 2026-11-13 | Dedicated Mistria-styled multiplayer menu instead of chained popups | Clear Join/Host/Settings entry and room for friend lists (structure replaced on 2026-12-02) |
| 2026-11-14 | Farmhand character stored on the farmhand's own computer | The game can only load a whole save; keeps solo saves untouched and needs no partial character loading |
| 2026-11-14 | Session clock never waits for menus or scenes; only the host's pause stops it | Matches Stardew; one player's inventory must not freeze everyone |
| 2026-11-14 | Both wallet modes (separate was the default until 2026-12-27; now shared is) | Matches Stardew (where gold is recorded changed on 2026-12-02) |
| 2026-12-02 | Gold is recorded only in the host's save (a ledger per farmhand), as in Stardew | Two records of the same gold (the host's pool and each farmhand's save) caused every wallet bug so far, and created gold when a guest left |
| 2026-12-02 | Menus follow Terraria's structure: Join and Host tabs, host settings before Play, no permanent HUD, personal preferences in the game's Settings | Fewer steps, hosting picks the farm directly, and the settings players never needed are out of sight |
| 2026-12-10 | Town rank is shared by default, with a separate setting; most progress is shared, settings to keep parts apart can follow | The rank opens town upgrades, which are world progress |
| 2026-12-11 | A farmhand joining with a higher rank does not raise the farm's rank | World progress belongs to the world, as in Terraria: a character does not bring another world's progress |
| 2026-12-27 | Steam becomes the main way to join, direct addresses the backup, the relay only for servers and players without Steam | Friends join without port forwarding, addresses or a server, and Valve's network carries the traffic |
| 2026-11-14 | A player whose day ends early waits at the overnight summary | Every day-ending path in the game runs through the same function, which the mod cannot cancel; holding the summary is the one point all paths share |
| 2026-12-27 | The menus shrink to what Steam joining needs: a Terraria-like window with Friends, Local and Servers; the relay leaves the menus; the host's rarer controls move to Farm settings | Too much was on screen for what most players do: pick a friend's farm |
| 2026-12-27 | Share by default: money, mines and town rank; anyone trades animals and decorates. The menus keep only password and money | Co-op players expect one farm; the options were guesses nobody asked for. Others come back when players ask |
| 2026-12-27 | The main story and the town's quests together, villagers and mine monsters in the same place for everyone | Maintainer's direction: only the character and its relationships stay personal |
| 2026-12-28 | After the first evening of real play: the helper works only while the game runs, the panel is in the journal instead of on F9, Escape goes back everywhere, the host picks who can join, logs are kept by themselves | The helper was off when it was needed, and nobody could find or leave the menus |
| 2026-12-28 | An optional line in Steam's launch options updates before the game starts | The files cannot change while the game runs; the player pastes the line, because Steam overwrites its settings while it runs |
| 2026-12-28 | Updates install themselves | Both players need the same version, and doing it by hand every time kept people from playing |
| 2026-12-29 | After the second evening of real play: no messages on the left about hosting, joining and sharing; friends' companions ask each other for open farms; a farmhand gets the tools the story hands out | The messages told nobody anything new, the farm did not show up for a Steam friend, and a farmhand had only a sword |
| 2026-12-30 | No pausing for everyone (replaces the host's pause of 2026-11-14) | Nobody needed it, and it was one more button |
| 2026-12-31 | Time stands still while every player is in a menu | A break together, without a button and without one player stopping the others |
| 2026-12-31 | A story scene plays only for the players who are there; the others get its result | It must not interrupt somebody busy elsewhere, and nobody may miss what it unlocks |
| 2026-12-31 | Quest items for the players who were there; items the story needs for everyone | As loot in Terraria, but nobody gets stuck |
| 2026-12-31 | Out of health: the clinic scene, then awake at home the same day with 75 % health and three quarters of the stamina that was left | Alone the next morning comes at once; together it would mean waiting for the others to go to bed |
| 2026-12-31 | Crafting time passes for everyone | The time is the farm's, and crafting should cost what it costs in single player |
| 2026-12-31 | With separate money the shipping bin pays whoever put the item in | Separate money means each earns their own, as in Stardew |
| 2026-12-31 | Kick and ban; anyone upgrades the house; animals' overnight rewards for everyone online | The farm is everyone's, and the host needs a way to remove somebody |

## 17. References

- Stardew Valley Wiki, [Multiplayer](https://stardewvalleywiki.com/Multiplayer):
  host and farmhands, shared and personal progress, wallet modes, when time
  pauses, host commands.
- Stardew Valley Wiki, [Day Cycle](https://stardewvalleywiki.com/Day_Cycle):
  all players must be asleep or passed out, then confirm the overnight screen,
  before the day is saved.
- ConcernedApe, [Stardew Valley 1.6 update notes](https://www.stardewvalley.net/stardew-valley-1-6-update/).
- Mods of Mistria Installer, [MMAPI documentation](https://github.com/Garethp/Mods-of-Mistria-Installer/tree/main/docs/MMAPI).
