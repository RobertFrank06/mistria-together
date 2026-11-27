#!/usr/bin/env bash
# Checks that Cargo.toml, manifest.toml and MT_VERSION agree (and match an
# optional tag such as v1.2.2 given as the first argument).
set -euo pipefail
cd "$(dirname "$0")/.."
cargo_v=$(sed -n 's/^version *= *"\(.*\)"/\1/p' companion/Cargo.toml | head -1)
manifest_v=$(sed -n 's/^version *= *"\(.*\)"/\1/p' mod/mt/manifest.toml | head -1)
boot_v=$(sed -n 's/^#macro MT_VERSION "\(.*\)"/\1/p' mod/mt/gml/MtBoot.gml | head -1)
echo "Cargo.toml=$cargo_v manifest.toml=$manifest_v MT_VERSION=$boot_v"
[ -n "$cargo_v" ] && [ "$cargo_v" = "$manifest_v" ] && [ "$cargo_v" = "$boot_v" ] \
    || { echo "version mismatch" >&2; exit 1; }
if [ $# -ge 1 ] && [ "${1#v}" != "$cargo_v" ]; then
    echo "tag $1 does not match version $cargo_v" >&2
    exit 1
fi
