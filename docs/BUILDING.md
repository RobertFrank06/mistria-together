# How it works and how to build it

See [DESIGN.md](../DESIGN.md) for the architecture and save-ownership boundaries.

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
