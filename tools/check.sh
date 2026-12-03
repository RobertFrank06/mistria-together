#!/usr/bin/env bash
# The checks that need no running game, in parts, so you run only what your
# change touches. The game scenarios are tools/gametest.py (see AGENTS.md).
#
#   tools/check.sh              every part below except `package`
#   tools/check.sh gml          mod scripts: lint and compile (seconds)
#   tools/check.sh rust         companion: fmt, clippy, tests
#   tools/check.sh versions     the three version strings agree
#   tools/check.sh package      build the release package and compile its GML
set -euo pipefail
REPO="$(cd "$(dirname "$0")/.." && pwd)"
cd "$REPO"

gml() {
    python3 tools/lint-gml.py
    tools/check-gml.sh
}
rust() {
    cargo fmt --all -- --check
    cargo clippy --workspace --all-targets --all-features -- -D warnings
    cargo test --workspace --all-features --locked
}
versions() { tools/check-versions.sh; }
package() {
    local out
    out="$(mktemp -d)"
    tools/package-mod.sh "$out"
    tools/check-gml.sh "$out/mt/gml"
    rm -rf "$out"
}

[ $# -gt 0 ] || set -- versions gml rust
for part in "$@"; do
    case "$part" in
        gml|rust|versions|package) echo "== $part"; "$part" ;;
        *) sed -n '2,9p' "$0"; exit 2 ;;
    esac
done
