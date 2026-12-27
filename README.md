# Mistria Together

Co-op multiplayer for [Fields of Mistria](https://www.fieldsofmistria.com/): play on one farm with your friends.

It has two parts:

- **the mod** (`mod/mt`, plain GML, installed with [MOMI](https://github.com/Garethp/Mods-of-Mistria-Installer)), which runs inside the game, and
- **the companion** (`companion/`, Rust), a small program you run next to the game. The game's scripting runtime cannot open network connections, so the companion does all the networking and talks to the mod through files in the game's save folder.

> Unofficial fan project, not affiliated with NPC Studio. Early software: back up your saves.
> Developed and play-tested on Linux (native build). CI builds and tests the Windows and macOS companions, but those builds have not yet been play-tested in game.

## What works

| | |
| --- | --- |
| Seeing each other | Other players appear as their own character: appearance, clothes, animations, tools and held items, name tag. Up to 8 players. A player in a story scene is hidden from the others until it ends. |
| Smooth movement | Movement is sent 20 times a second over UDP and played back on a short delay, evenly also when packets come late or a player stops and starts. |
| One shared farm | Guests load the host's world when they join and again every morning. In between, changes are shared live in both directions: objects placed, removed or damaged, soil tilled and watered, chest contents. Items dropped on the ground are visible to everyone in that place, and only one player can pick one up. A chest or the shipping bin is open for one player at a time. |
| Shared time | One session clock. A menu, shop or scene only freezes your own game; it catches up when it closes. Time-skipping actions (timed recipes, scene time jumps, oversleeping) do not move the session clock. The host can pause the game for everyone from the `F9` panel. The host's day length applies to everybody. |
| Group day end | Going to bed means "I am ready". The night starts when every online player is ready (in bed, or passed out and waiting at their overnight summary). At 2:00 everyone passes out. A player who leaves stops counting. |
| Farmhands | Join from the title screen. Your character is a dedicated save on your own computer for that farm, created the first time you join (you pick a name, then the game's character creation opens in the world). Your solo saves are never touched by joining; the one exception is when you choose to turn a copy of the host's farm into your farmhand save, which is backed up first. |
| Money | As in Stardew Valley, the host's save is the only record of everyone's gold. Separate wallets by default: each player keeps their own gold, and the shipping bin's value is totalled by the host and split evenly between the players online. The host chooses the wallet in Host settings before playing, or switches it from the `F9` panel (then it takes effect the next morning). Switching adds up, or splits evenly, the gold of every farmhand of the farm, including those who are offline; they get their share when they next join. Leaving or joining never moves gold. |
| Shared progress | Museum donations (a completed set rewards every player online), the deepest mine floor reached, world unlocks (bridges, repaired places), animal care and the town rank are shared. The farm has one town rank: everybody's renown earned on this farm counts; a player who joins with a higher rank does not raise the farm. Rank rewards go to each player's own renown chest. The host can keep ranks separate (Host settings or the `F9` panel). |
| Mines (experimental) | Shared mine floors (a host option in Host settings and the `F9` panel, off by default and remembered with the farm): players on the same floor see the same layout and share breakable objects. The monsters are the same for everyone and a kill counts for all; their drops go to whoever killed them. |
| Staying connected | The game keeps running when its window loses focus. Guests reconnect by themselves if the host restarts or the connection drops. Until they are back they can walk around and go to bed, but not use the farm (chests, tools, planting). |
| Joining friends | Friends on Steam who have a farm open are listed in the Join tab, and the host can invite friends from the `F9` panel. **New, and not yet tried between two real Steam accounts**; joining on the same network or by address is the backup. |

## What does not (yet)

- Each player keeps their own inventory, skills, relationships and story progress.
- Mounts and the host's pet are drawn for the others (a farmhand cannot pet it). NPCs and wild animals are simulated by each game on its own; the monsters of a shared mine floor are the same in every game and a kill counts for everyone (where one stands is each game's own, and its drops go to who killed it).
- A finished building reaches the other players a moment later (they get a fresh copy of the farm), and the host removing one removes it for everyone. Only the host can rename or remove a building; a farmhand who tries is told so.
- Not everything is shared live yet: some host-owned state (animals' details, house upgrades, decor) and placed objects in a room the other player is not in can still differ until the next morning's snapshot.
- Only the host can adopt or sell animals, or put up wallpaper and flooring; a farmhand who tries is told so and loses nothing. Everyone can use the daycare. A farmhand who presses Build on a finished construction site asks the host, who builds it; everyone gets the new building a moment later. If the host cannot (the materials are not all in on the host's farm), the farmhand is told.
- Items dropped in a place nobody else is in appear when someone enters, taken from the host's list of items still on the ground.
- Changes to the farm during the day (placing, breaking, harvesting) go through the host. If two players act on the same thing at the same moment, the change that reaches the host first wins and the other is undone on the farm. What the other player already got in hand stays: two players harvesting the same crop can both get the item.
- In a shared wallet, a purchase the host's balance cannot cover is refused with a message, but the item is already in the buyer's inventory: its cost is taken from that player's next earnings instead.
- A farmhand's save is only written while joined, after the host's world was loaded. Leaving through `F9`, the game's return to the main menu or Exit to desktop saves it too; a crash or closing the window does not. If the host's game closes during the day, the farmhand's day since the morning is not kept.
- Everyone must have the same version of Fields of Mistria: a farmhand on another game version than the host's is refused. Other mods are not required to match: a different list only shows a notice, and an item from a mod the other player lacks shows as an unknown item to them (it is kept for the player who has it).
- Townsfolk are each player's own, but only one player can be engaged or married to a townsperson: their romance choice is locked for the others while that player is online.
- Fire follows the host's "can burn fruit trees" setting on the shared farm. The overnight farm work (animals, debris) counts the ranching perks of every player online.
- If the host plays days alone, a farmhand who joins later gets the morning's letters (birthdays included) and a festival's quest. As far as the game's code shows, no other quest starts by date.
- A date photo hung while others are online shows the same picture to everyone. Fire Breath's glow, the fishing bobber and thread are drawn for the others; Fire Breath's flames are drawn as well; the carried animal's cosmetics are not.
- Every player in a session is trusted. Anyone who joins (with the password, if one is set) can change shared state: gold in a shared wallet, dropped items, farm objects. Play with people you trust, and use a strong password when your port is open to the internet (a short number can be guessed in minutes).
- A farmhand's character is tied to a sidecar file in `mod_data/mistria_together/saves/`. If the save file is copied somewhere without that folder (for example by a cloud sync that skips it), it loads as an ordinary save of the host's farm, and Join will refuse it. Copy the `mod_data/mistria_together` folder together with the saves.
- Passwords are stored in clear text on your computer (a host's with its farm, a guest's in the mod's settings file). Do not reuse an important password.
- When you join by address, traffic is not encrypted. Use a VPN such as Tailscale, or play on a network you trust.

## Install

Everyone who plays needs both parts, in the same version.

1. Install [MOMI](https://github.com/Garethp/Mods-of-Mistria-Installer/releases) 0.19.1 or newer (needed for game version 1.0.9) and run it once so it creates its mods folder.
2. Download the companion package for your system from the [releases page](https://github.com/RobertFrank06/mistria-together/releases): `MistriaTogether-windows.zip`, `MistriaTogether-linux.tar.gz`, or `MistriaTogether-macos.tar.gz`.
3. Extract the complete package and run `mistria-together` (Windows: `mistria-together.exe`) once. It installs a background companion and copies the extracted `mt` folder into the MOMI mods folder. If it cannot find the folder, copy the package's `mt` folder into MOMI's mods folder yourself.
   The program is not code-signed, so your system may stop it the first time:
   - **Windows:** if SmartScreen says "Windows protected your PC", choose **More info**, then **Run anyway**.
   - **macOS:** if it "cannot be opened" or "cannot be verified", open **System Settings > Privacy & Security** and choose **Open Anyway** (on older versions: right-click the program and choose **Open**), then run it again.
4. Open MOMI and press Install. MOMI needs the extracted folder with `manifest.toml` directly inside `mt`; the optional ZIP is for manual distribution only. Remove any other multiplayer mod first.

**Updating:** do steps 2 to 4 again with the new package (run it, then press Install in MOMI), and restart the game. Everyone who plays together needs to update.

To undo the companion setup, run `mistria-together uninstall` from a terminal in the extracted package folder (`./mistria-together uninstall` on Linux and macOS). This removes its background startup and installed companion; remove the mod through MOMI separately.

## Play

1. Start Fields of Mistria. The helper runs in the background after setup.
2. Choose **Multiplayer** in the title menu, below **New Game**. It has two tabs, **Join** and **Host**.
3. **Host:** pick one of your farms, check **Host settings** (password, separate or shared wallet, shared mines, shared or separate town rank), then **Play**. The farm loads and hosting starts. The settings are stored with that farm for next time. **New** starts a new game; host it from inside. To host the farm you are playing, press `F9`, then **Host this farm**.
4. **Join:** one list with up to three parts. **Friends** are your Steam friends who have a farm open, **Local** are farms on your network, and **Servers** are addresses you saved. A locked farm asks for its password when you choose it.
5. Then **Continue as <name>** with your farmhand on that farm, or **Create farmhand** on your first visit (name, then the game's character creation). A farmhand save cannot be played without its host: loading it from the normal load menu sends you back to the title. The same farmhand cannot play from two computers at once: the second one is turned away.
6. While playing, `F9` opens a small panel: who is online with their ping, the last chat lines, **Say something** (a short text line for everyone), and **Leave** / **Stop hosting**. The host also has **Invite friends** (Steam), **Pause game** and **Farm settings** (wallet, shared mines, town rank, and the addresses others can join at). There is no permanent status in the corner: joining and leaving are short notices, problems are popups. The first time you are online after starting the game, a notice names the key that opens the panel. Under the game's **Settings > Multiplayer** you change whether names are shown and the multiplayer key (F5 to F11), and, while playing, copy the logs for a bug report.

### Ways to join

1. **Steam (the main way).** Both of you own the game on Steam and are Steam friends. The host opens a farm; you pick it under **Friends**, choose **Join Game** on the host in Steam, or take an invitation. No address and no port forwarding. On Windows and macOS your game has to be running already when you choose **Join Game**. On Linux this needs the game's native Linux version, not Proton. This is new and has not been tried between two real accounts yet; if it does not work for you, use the next way and please send a bug report.
2. **By address (the backup).** Farms on the same network appear under **Local** by themselves. For anything else, **Add server** takes a host name or address, joins it once or saves it with a name. Over the internet, use a VPN such as Tailscale, or forward TCP and UDP port 7777 on the host's router. The host finds their addresses in `F9` > **Farm settings**.

Nobody needs a server to play together. For a machine that is always on, see [Relay server](#relay-server-optional).

The host owns the shared farm, time, weather, upgrades and decor. A guest's game adopts that world snapshot, while the guest keeps their own inventory, skills, relationships and story progress (gold is kept in the host's save, see Money above). A first backup of a farmhand save is kept under `mod_data/mistria_together/backups/` and is never overwritten on reconnect. A farmhand plays without the main story (no pet arrival, journal tutorial or Mistril trophy scene); the host has them.

### Command line

```text
mistria-together logs
mistria-together uninstall
```

Hosting and joining happen in the game's Multiplayer menu, with the companion running in the background.

`logs` writes a ZIP for a bug report to your desktop (or downloads folder): the mod's and the companion's logs, the versions and your settings without passwords and with addresses blanked. It never contains saves. The logs do name the addresses you hosted or joined, so look before attaching it somewhere public. The same is in the game: while playing, open the game's **Settings > Multiplayer** and choose **Copy** under **Logs for a bug report**.

Other options: `--data-dir <folder>` if the game's data folder is not found automatically, and `--instance <name>` together with the environment variable `MISTRIA_TOGETHER_INSTANCE=<name>` on the game, to run two games on one machine.

### Settings

`mod_data/mistria_together/mistria_together.json` in the game's data folder (`%LOCALAPPDATA%\FieldsOfMistria` on Windows, `~/.local/share/FieldsOfMistria` on Linux, `~/Library/Application Support/FieldsOfMistria` on macOS) is created on first run:

| Key | Default | |
| --- | --- | --- |
| `menu_key` | `"F9"` | Key that opens Multiplayer. Settings > Multiplayer steps through F5 to F11; any other key or chord (such as `"SHIFT+F5"`) goes in this file. |
| `name_tags` | `true` | Names above other players. |
| `join_passwords` | `{}` | Passwords of locked farms you joined, by address; filled in for you. A host's own password is stored with its farm. |
| `relay` | `""` | Only for hosting through a [relay server](#relay-server-optional): its address. Empty = host from this computer. |
| `friends` | `[]` | Saved servers (`name` and `address`), managed from the Join menu. |
| `draw_delay` | `5` | How far behind real time other players are drawn, in frames (2 to 30). Higher is smoother on a bad connection, lower is more immediate. |
| `send_interval` | `3` | Frames between position updates (1 to 10); 3 is 20 per second. |
| `no_focus_pause` | `true` | Keep the game running when its window loses focus while online. |

### Relay server (optional)

Not needed to play with friends. A relay is a small session server without a game, for a machine that is always on (a small VPS is enough) or for players without Steam. The host's game still runs the farm; the relay only passes the traffic on.

```text
mistria-together relay [--port 7777] [--password PW]
```

The host writes its address as `relay` in the settings file (see above) before starting the game; **Host settings** then shows it and can switch it off. Guests join the relay's address with **Add server**. The password can also be given in the `MISTRIA_TOGETHER_PASSWORD` environment variable, which keeps it out of the process list.

A relay started **without** `--password` asks guests for the farm's password from Host settings. A relay started **with** one asks everybody for that password, so leave the farm's password the same (a different one is refused). Anyone who knows a relay's password, or can reach a relay without one, can host there while you are not, but a farmhand leaves any host that does not hold the farm's own key.

### Troubleshooting

- **"Steam is not connected" under Friends:** Steam has to be running and signed in on the same computer as the game. Join by address meanwhile.
- **"The Mistria Together helper is not running" in game:** run the installer once, or start `mistria-together`. The background companion writes `companion.log` in its install folder (with `--instance`, `companion_<name>.log`). If it runs but says *waiting for the game*, it is looking in the wrong place: pass `--data-dir`. For the background companion, run `mistria-together install --data-dir <folder>` once; the folder is remembered.
- **A farm on the same network is not listed under Local:** a firewall may be dropping the discovery broadcast. Allow incoming UDP 7778 on the joining computer, or add the host by address with **Add server**.
- **"Cannot reach ..." when joining:** the host must be in the farm and hosting it, and the host's port 7777 must be reachable over TCP and UDP. On Windows, allow Mistria Together in the firewall, for public networks too if that is what your network or VPN is set to. With a VPN, use the host's address in that VPN (**Farm settings** in the `F9` panel lists the ones it can find; ZeroTier and others show it in their own window). Tailscale avoids the question entirely. If only UDP is blocked the session still works, movement just rides on TCP.
- **"The host runs version ... and you run ..."** or **"mod version mismatch":** everyone needs the same release of both parts; see *Updating* above.
- Logs: **Logs for a bug report** in the game's Settings > Multiplayer while playing (or `mistria-together logs`) collects everything into one ZIP. By hand: `companion.log` in the companion's install folder, and `mod_data/mistria_together/logs/mistria_together.log`.

## How it works

See [DESIGN.md](DESIGN.md) for the architecture and save-ownership boundaries.

```text
 game (GML mod)  <-- files -->  companion  <== TCP + UDP ==>  hub  <==>  other companions  <-- files -->  their game
```

- **File bridge** (`mod/mt/gml/MtIpc.gml`, `companion/src/bridge.rs`). Both sides exchange numbered JSON batches in the game's data folder, first writing to a temporary file and then renaming it into place. The mod also sends menu choices through a control file; the companion reports session status and LAN discoveries back to the game. Sequence numbers let both sides read messages in order without sharing or partially reading a file.
- **Hub** (`companion/src/hub.rs`). The host's companion runs a small session server in-process. Reliable traffic goes over TCP. Movement goes over UDP with automatic TCP fallback per player.
- **Steam** (`companion/src/steam.rs`, `tunnel.rs`). The companion uses the Steam library that comes with the game to carry the same connections through Valve's network, and to list friends with an open farm. It is connected only while the game runs.
- **Local discovery** (`companion/src/lan.rs`). Hosts periodically broadcast a small UDP beacon on the local network. Other companions show those sessions in the in-game join menu. Beacons do not cross the internet or VPNs, so friends elsewhere join through Steam or an address.
- **Players** (`MtPlayers.gml`). Poses carry the sender's frame number; the receiver interpolates on that timeline and bends its playback speed slightly to hold a constant delay.
- **World** (`MtSync.gml`). Snapshots use the game's own save serializer and loader, shipped through the companion as a compressed file. Live changes are found by comparing the grid you stand in with a private copy, a slice per frame, densest around the player.

## Building and testing

```bash
cargo test                      # companion: unit tests + real-socket, real-file session tests
cargo build --release           # target/release/mistria-together
tools/package-mod.sh            # dist/MistriaTogether-mod.zip (without the developer test hooks)
```

`tools/rig.sh` (Linux) sets up an isolated copy of the game with its own save folder, and `tools/gametest.py run` drives real instances headless under gamescope against each other through scenario files (`tools/gametest/scenarios/`; `--changed` or `--tag <area>` runs only part of them); `tools/lint-gml.py` checks the mod's GML statically; `MISTRIA_TOGETHER_DEV` turns on the mod's test hooks (`mod/mt/gml/MtDev.gml`). The rig never touches your real install or saves. The rig is timing-sensitive, so a failed scenario is retried once by default (`--retries`); a scenario that only passes on the retry is reported as such.

Pushing a version tag runs tests and builds release packages for Linux, Windows and macOS. Each package contains the companion, the extracted MOMI mod folder, a convenience mod ZIP, license, and a short first-run guide.

## License

GPL-3.0-or-later. The mod builds on [MMAPI](https://github.com/Garethp/Mods-of-Mistria-Installer), which is GPL-3.0-or-later.
