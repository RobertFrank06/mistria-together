# Help

Troubleshooting and the things most players never need.

## Troubleshooting

- **"Steam is not connected" under Friends:** Steam has to be running and signed in on the same computer as the game. Join by address meanwhile.
- **A friend's farm is not listed under Friends:** both of you need version 1.7.2 or newer and Steam online (not invisible, game details not private), and the farm has to be open to **Steam friends**, not only to invited ones. An invitation works either way.
- **"The Mistria Together helper is not running" in game:** run the installer once and press **Try again**. The helper is the part that talks to Steam and the network, which the game cannot do for mods. It starts with the game and ends with it. It writes `companion.log` in its install folder (with `--instance`, `companion_<name>.log`). If it runs but says *waiting for the game*, it is looking in the wrong place: pass `--data-dir`. For the background companion, run `mistria-together install --data-dir <folder>` once; the folder is remembered.
- **The game does not start from Steam after uninstalling Mistria Together:** delete its line from the game's Launch Options in Steam.
- **An update did not go in:** `companion_update.log` (or `companion_play.log`, with the line in Launch Options) in the helper's install folder says why. If some mods are switched off in MOMI, updates are left to you (MOMI's automatic way would switch them on): install by hand as the [first time](../README.md#install).
- **A farm on the same network is not listed under Local:** a firewall may be dropping the discovery broadcast. Allow incoming UDP 7778 on the joining computer, or add the host by address with **Add server**.
- **"Cannot reach ..." when joining:** the host must be in the farm and hosting it, and the host's port 7777 must be reachable over TCP and UDP. On Windows, allow Mistria Together in the firewall, for public networks too if that is what your network or VPN is set to. With a VPN, use the host's address in that VPN (**Settings** in the Multiplayer panel lists the ones it can find; ZeroTier and others show it in their own window). Tailscale avoids the question entirely. If only UDP is blocked the session still works, movement just rides on TCP.
- **"The host runs version ... and you run ..."** or **"mod version mismatch":** everyone needs the same release of both parts; see [Install](../README.md#install).

## Logs

After every game its logs are kept as a ZIP, the last ten of them, in the `logs` folder of the helper's install folder: `%LOCALAPPDATA%\MistriaTogether\logs` on Windows, `~/.local/share/mistria-together/logs` on Linux, `~/Library/Application Support/MistriaTogether/logs` on macOS. Attach the one of the game that went wrong to your bug report. `mistria-together logs` makes one now, on your desktop.

A ZIP holds the logs of the mod, the helper and the game, the versions, and your settings without passwords and with addresses blanked. It never contains saves. The logs do name the addresses you hosted or joined, so look before attaching one somewhere public.

## Good to know

- Everyone in a session is trusted: a player can change the farm and spend shared gold. Use a password when your port is open to the internet.
- Joining by address is not encrypted. Use Steam, a VPN such as Tailscale, or a network you trust.
- Farm passwords are stored in clear text on your computer. Do not reuse an important one.
- Your character on a friend's farm needs the folder `mod_data/mistria_together` next to the saves. Copy both when you move to another computer.
- A first backup of that character is kept in `mod_data/mistria_together/backups/` and never overwritten.
- If two players do the same thing in the same moment (harvest one crop, sell one animal), both can get the reward.

## Settings

`mod_data/mistria_together/mistria_together.json` in the game's data folder (`%LOCALAPPDATA%\FieldsOfMistria` on Windows, `~/.local/share/FieldsOfMistria` on Linux, `~/Library/Application Support/FieldsOfMistria` on macOS) is created on first run:

| Key | Default | |
| --- | --- | --- |
| `name_tags` | `true` | Names above other players. |
| `join_passwords` | `{}` | Passwords of locked farms you joined, by address; filled in for you. A host's own password is stored with its farm. |
| `relay` | `""` | Only for hosting through a [relay server](#relay-server): its address. Empty = host from this computer. |
| `friends` | `[]` | Saved servers (`name` and `address`), managed from the Join menu. |
| `draw_delay` | `5` | How far behind real time other players are drawn, in frames (2 to 30). Higher is smoother on a bad connection, lower is more immediate. |
| `auto_update` | `true` | Install new versions when the game is closed. |
| `send_interval` | `3` | Frames between position updates (1 to 10); 3 is 20 per second. |
| `no_focus_pause` | `true` | Keep the game running when its window loses focus while online. |

## Command line

```text
mistria-together logs
mistria-together uninstall
```

Hosting and joining happen in the game's Multiplayer menu, with the helper started by the game.

`logs` writes a ZIP for a bug report to your desktop (or downloads folder); see [Logs](#logs).

Other options: `--data-dir <folder>` if the game's data folder is not found automatically, and `--instance <name>` together with the environment variable `MISTRIA_TOGETHER_INSTANCE=<name>` on the game, to run two games on one machine.

## Relay server

Not needed to play with friends. A relay is a small session server without a game, for a machine that is always on (a small VPS is enough) or for players without Steam. The host's game still runs the farm; the relay only passes the traffic on.

```text
mistria-together relay [--port 7777] [--password PW]
```

The host writes its address as `relay` in the settings file (see above) before starting the game; **Host settings** then shows it and can switch it off. Guests join the relay's address with **Add server**. The password can also be given in the `MISTRIA_TOGETHER_PASSWORD` environment variable, which keeps it out of the process list.

A relay started **without** `--password` asks guests for the farm's password from Host settings. A relay started **with** one asks everybody for that password, so leave the farm's password the same (a different one is refused). Anyone who knows a relay's password, or can reach a relay without one, can host there while you are not, but a farmhand leaves any host that does not hold the farm's own key.

## Uninstall

To undo the companion setup, run `mistria-together uninstall` from a terminal in the extracted package folder (`./mistria-together uninstall` on Linux and macOS). This removes its startup and the installed helper; remove the mod through MOMI separately.
