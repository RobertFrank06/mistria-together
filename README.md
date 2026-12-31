<p align="center">
  <img src="docs/ui/banner.png" alt="Two players by the fountain in town" width="100%">
</p>

<h1 align="center">Mistria Together</h1>

<h3 align="center">One farm in Fields of Mistria, for you and your friends.</h3>

<p align="center">
  <a href="https://github.com/RobertFrank06/mistria-together/releases/latest"><img alt="Latest release" src="https://img.shields.io/github/v/release/RobertFrank06/mistria-together?label=release&color=d9829b"></a>
  <img alt="Windows, Linux and macOS" src="https://img.shields.io/badge/platform-Windows%20%7C%20Linux%20%7C%20macOS-6f9a8d">
  <img alt="No player limit" src="https://img.shields.io/badge/players-no%20limit-9a7fb8">
</p>

<p align="center">
  <a href="https://github.com/RobertFrank06/mistria-together/releases/latest"><b>Download</b></a>
  &nbsp;·&nbsp; <a href="#install">Install</a>
  &nbsp;·&nbsp; <a href="#play">Play</a>
  &nbsp;·&nbsp; <a href="#what-you-share">What you share</a>
  &nbsp;·&nbsp; <a href="docs/HELP.md">Help</a>
</p>

---

Open your farm from the title screen, and your friends join through Steam with their own character. You farm, explore and go to bed together.

<table>
<tr>
<td width="50%"><img src="docs/ui/join_tab.png" alt="The Multiplayer window with friends, local farms and servers"><br><b>Join from the title screen.</b> Farms of your Steam friends and on your network show up by themselves.</td>
<td width="50%"><img src="docs/ui/house.png" alt="Two players in the farmhouse"><br><b>One house for everyone.</b> Decorate it together and keep your things in the same chests.</td>
</tr>
<tr>
<td><img src="docs/ui/town.png" alt="Two players in town under a pink tree"><br><b>One world.</b> The same day, the same weather, the same town.</td>
<td><img src="docs/ui/beach.png" alt="Two players on the pier at the beach"><br><b>Go where you like.</b> Nobody has to stay close to the host.</td>
</tr>
</table>

> [!NOTE]
> Unofficial fan project, not affiliated with NPC Studio. Everyone needs their own copy of the game. It is still early, so back up your saves.

## Install

Everyone who plays does this, with the same version of the mod and the game.

1. Install [MOMI](https://github.com/Garethp/Mods-of-Mistria-Installer/releases) (the mod installer, 0.19.1 or newer) and open it once.
2. Download **MistriaTogether** for your system from the [releases page](https://github.com/RobertFrank06/mistria-together/releases/latest) and extract it.
3. Run the installer in it: `Install.bat` on Windows, `install.sh` on Linux and macOS.
4. Open MOMI and press **Install**.

The program is not signed. Windows: **More info**, then **Run anyway**. macOS: **System Settings > Privacy & Security > Open Anyway**.

From version 1.7.1 on, updates install themselves: a new one is downloaded while you play and goes in when you close the game.

To have them installed when you press Play instead, paste the line that the installer shows into Steam once: right-click the game > Properties > Launch Options. Steam then starts the game through Mistria Together, which updates first if there is something new. If you uninstall Mistria Together, delete that line too.

## Play

- **Host:** title screen, **Multiplayer > Host**, pick your farm, **Play**.
- **Join:** title screen, **Multiplayer > Join**, pick your friend. The first time, you make a character for that farm. Your own saves are not touched.

You see each other under **Friends** if you are friends on Steam, and under **Local** on the same network. Otherwise the host's address works with **Add server** ([help](docs/HELP.md#troubleshooting)).

While you play, open the journal and press **Multiplayer**: who is here, invite friends, chat, leave.

> On Linux, joining through Steam needs the native version of the game.

## What you share

| Together | Your own |
| --- | --- |
| The farm, its buildings and animals | Your character, bag and tools |
| The house: everyone lives in it | Skills, spells and recipes |
| Money (the host can choose separate) | Hearts and dating |
| Time, weather and going to bed | A spouse from the town, and children |
| The story, town quests and the request board | Heart quests and mail |
| Mines and their monsters, museum, town rank | Fish and bugs you catch |

The day ends when everyone is in bed (or most players, if the host likes), and two of you fit in one. You can also marry each other: hold a flower or an engagement ring next to the other player and propose, pick the day, and the town comes to your wedding. After that you can have children together. Menus do not stop the clock, unless everyone has one open. Making something that takes time moves the clock for everyone.

## Good to know

- A story scene plays for everyone in the same place, each with their own character. If you are elsewhere you play on, and still get what it unlocks.
- Quest rewards go to the players who were there. What the story needs goes to everyone.
- Out of health, you wake up at Valen's and then at home, the same day, a bit weaker.
- With separate money, the shipping bin pays whoever put the item in.
- Anyone can upgrade the house. Only the host can remove or rename buildings.
- The host can remove a player, or ban them, under **Multiplayer > Players** in the journal.
- The pet is the host's, but everyone can pet it.
- The map in the journal shows where the others are.
- If the host closes the game without sleeping, that day is lost, as in a solo game.

## More

- [Help](docs/HELP.md): problems, settings, playing without Steam, uninstall
- [How it works and how to build it](docs/BUILDING.md)
- Found a bug? Open an [issue](https://github.com/RobertFrank06/mistria-together/issues) with the [logs of that game](docs/HELP.md#logs).

## License

GPL-3.0-or-later, like [MMAPI](https://github.com/Garethp/Mods-of-Mistria-Installer), which the mod builds on.
