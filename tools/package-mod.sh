#!/usr/bin/env bash
# Stage the extracted mod folder MOMI installs and build a convenience ZIP.
set -euo pipefail
REPO="$(cd "$(dirname "$0")/.." && pwd)"
OUT="$(mkdir -p "${1:-$REPO/dist}" && cd "${1:-$REPO/dist}" && pwd)"
rm -rf "$OUT/mt"
cp -R "$REPO/mod/mt" "$OUT/mt"
# The developer test hooks (cheats driven by an environment variable) are not shipped.
cp "$REPO/tools/MtDev.release.gml" "$OUT/mt/gml/MtDev.gml"
rm -f "$OUT/MistriaTogether-mod.zip"
PY="$(command -v python3 || command -v python)"
# Zip the staged folder (with the stub), never the source tree.
( cd "$OUT" && "$PY" -m zipfile -c "$OUT/MistriaTogether-mod.zip" mt )
# Check what was shipped: both the folder and the ZIP must carry the stub.
cmp -s "$REPO/tools/MtDev.release.gml" "$OUT/mt/gml/MtDev.gml" \
  || { echo "package-mod: staged MtDev.gml is not the release stub" >&2; exit 1; }
"$PY" - "$OUT/MistriaTogether-mod.zip" "$REPO/tools/MtDev.release.gml" <<'PYEOF'
import sys, zipfile
with zipfile.ZipFile(sys.argv[1]) as z:
    shipped = z.read("mt/gml/MtDev.gml")
if shipped != open(sys.argv[2], "rb").read():
    sys.exit("package-mod: the ZIP's mt/gml/MtDev.gml is not the release stub")
PYEOF
echo "$OUT/MistriaTogether-mod.zip"
