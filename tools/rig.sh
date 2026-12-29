#!/usr/bin/env bash
# Developer test rig: an isolated copy of the game with the mod installed, run
# headless under gamescope with its own save directory. Never touches the real
# install or real saves.
#
#   tools/rig.sh setup            copy the game into the rig (once)
#   tools/rig.sh install          install MMAPI + this mod into the rig copy
#   tools/rig.sh run <p> [env..]  run instance <p> (p1, p2, ...) headless
#   tools/rig.sh cmd <p> '<json>' queue a dev command for instance <p>
#   tools/rig.sh state <p>        print instance <p>'s dev state
#   tools/rig.sh stop             kill all rig instances and their companions
#
# Environment: MT_RIG (rig folder, default ~/.local/state/mistria-together-rig),
# MT_GAME (game folder to copy), MT_MOMI (MOMI's CLI).
set -euo pipefail

REPO="$(cd "$(dirname "$0")/.." && pwd)"
# Disk, not the RAM-backed $XDG_RUNTIME_DIR: the game copy lives here and must
# survive a logout or reboot.
RIG="${MT_RIG:-${XDG_STATE_HOME:-$HOME/.local/state}/mistria-together-rig}"
GAME_SRC="${MT_GAME:-$HOME/.local/share/Steam/steamapps/common/Fields of Mistria}"
# MOMI's CLI: $MT_MOMI, else one on the PATH, else <rig>/momi,
# else the maintainer's folder.
MOMI="${MT_MOMI:-$(command -v ModsOfMistriaInstaller-cli-linux 2>/dev/null || echo "$RIG/momi/ModsOfMistriaInstaller-cli-linux")}"
[ -x "$MOMI" ] || MOMI="$HOME/Gamestuff/ModsOfMistriaInstaller-cli-linux"
FAKE_HOME="$RIG/home"
GAME="$FAKE_HOME/.local/share/Steam/steamapps/common/Fields of Mistria"

ipc() { echo "$RIG/$1/FieldsOfMistria/mod_data/mistria_together/ipc"; }

case "${1:-}" in
setup)
    mkdir -p "$GAME"
    cp "$GAME_SRC"/FieldsOfMistria "$GAME_SRC"/*.so* "$GAME_SRC"/*.toml "$GAME"/
    cp "$GAME_SRC"/open-source-licenses.html "$GAME"/ 2>/dev/null || true
    # Game 1.0.9 and newer keep the sound banks beside the archive.
    if [ -d "$GAME_SRC/audio" ]; then cp -r "$GAME_SRC/audio" "$GAME"/; fi
    # Always the pristine archive: the installer's backup when assets.zip is
    # modded. After a game update the backup is the old version, so look first.
    if unzip -l "$GAME_SRC/assets.zip" | grep mmapi >/dev/null && [ -f "$GAME_SRC/assets.bak.zip" ]; then
        cp "$GAME_SRC/assets.bak.zip" "$GAME/assets.zip"
    else
        cp "$GAME_SRC/assets.zip" "$GAME/assets.zip"
    fi
    rm -f "$GAME/assets.bak.zip"
    echo "rig game copy at $GAME"
    ;;
install)
    rm -rf "$GAME/mods"
    mkdir -p "$GAME/mods"
    cp -r "$REPO/mod/mt" "$GAME/mods/mt"
    ( cd "$GAME" && HOME="$FAKE_HOME" EXIT_ON_COMPLETE=true "$MOMI" "${@:2}" )
    ;;
run)
    p="$2"; shift 2
    mkdir -p "$RIG/$p/FieldsOfMistria"
    if [ ! -f "$RIG/$p/FieldsOfMistria/settings.json" ] && [ -f "$HOME/.local/share/FieldsOfMistria/settings.json" ]; then
        sed -e 's/"borderless_fullscreen": true/"borderless_fullscreen": false/' \
            -e 's/"global_volume": [0-9.]*/"global_volume": 0/' \
            -e 's/"window_x": [0-9]*/"window_x": 960/' -e 's/"window_y": [0-9]*/"window_y": 540/' \
            "$HOME/.local/share/FieldsOfMistria/settings.json" > "$RIG/$p/FieldsOfMistria/settings.json"
    fi
    # MT_RIG_SIZE: the screen, for example 854x480 (as little room as 720p and 1440p
    # give the menus) or 640x360.
    size="${MT_RIG_SIZE:-960x540}"; W="${size%x*}"; H="${size#*x}"
    if [ -f "$RIG/$p/FieldsOfMistria/settings.json" ]; then
        sed -i -e "s/\"window_x\": [0-9]*/\"window_x\": $W/" -e "s/\"window_y\": [0-9]*/\"window_y\": $H/" \
            "$RIG/$p/FieldsOfMistria/settings.json"
    fi
    cd "$GAME"
    # Short of memory, the kernel must kill a rig game, never the desktop.
    echo 1000 2>/dev/null > /proc/self/oom_score_adj || true
    # A test game must never reach the player's Steam: it would show them as
    # playing and unlock achievements on their account (this happened). The
    # game's Steam library finds the Steam client through the home folder, so
    # the game gets another home, and does not see the real client at all.
    command -v bwrap >/dev/null || { echo "rig: bubblewrap (bwrap) is needed to keep test games away from Steam" >&2; exit 1; }
    hide=()
    for d in "$HOME/.steam" "$HOME/.local/share/Steam" "$HOME/.var/app/com.valvesoftware.Steam"; do
        if [ -d "$d" ]; then hide+=(--tmpfs "$(readlink -f "$d")"); fi
    done
    exec env -u SteamAppId -u SteamGameId -u SteamClientLaunch -u STEAM_RUNTIME \
        XDG_DATA_HOME="$RIG/$p" MISTRIA_TOGETHER_DEV="${MISTRIA_TOGETHER_DEV:-new}" "$@" HOME="$FAKE_HOME" \
        gamescope --backend headless -W "$W" -H "$H" -w "$W" -h "$H" -- \
        bash -c 'ulimit -c 0; exec "$@"' _ bwrap --dev-bind / / "${hide[@]}" --die-with-parent --chdir "$GAME" -- ./FieldsOfMistria ${MT_RIG_FPS:+--fps "$MT_RIG_FPS"}
    ;;
cmd)
    d="$(ipc "$2")"; mkdir -p "$d"
    n=0; [ -f "$d/.dev_cmd_next" ] && n="$(cat "$d/.dev_cmd_next")"
    printf '%s' "$3" > "$d/dev_cmd.tmp" && mv "$d/dev_cmd.tmp" "$d/dev_cmd_$n.json"
    echo $((n + 1)) > "$d/.dev_cmd_next"
    ;;
state)
    cat "$(ipc "$2")/dev_state.json"; echo
    ;;
stop)
    pkill -f "$GAME/FieldsOfMistria" 2>/dev/null || true
    # The companions the runner started: a leftover one keeps its folder lock,
    # and every later join fails.
    pkill -f "mistria-together daemon --data-dir $RIG/" 2>/dev/null || true
    # Only this rig's gamescopes (running in the rig's game copy), not every
    # headless gamescope of the user.
    # A game left without its gamescope shows as `./FieldsOfMistria` (with
    # its reaper): match those by their folder too.
    for pid in $(pgrep -f "FieldsOfMistria" || true); do
        case "$(readlink "/proc/$pid/cwd" 2>/dev/null)" in
            "$RIG"*) kill -9 "$pid" 2>/dev/null || true ;;
        esac
    done
    for pid in $(pgrep -f "gamescope --backend headless" || true); do
        case "$(readlink "/proc/$pid/cwd" 2>/dev/null)" in
            "$RIG"*) kill "$pid" 2>/dev/null || true ;;
        esac
    done
    ;;
*)
    sed -n '2,12p' "$0"; exit 2
    ;;
esac
