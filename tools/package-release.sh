#!/bin/bash
# Packs the built title into dist/OutRun2006-PS5-v<version>.zip: the title only, with none of the game's files.
#   tools/package-release.sh 1.0.0
# Run ./build.sh ps5 first. The zip holds one folder, PPSA99808:
#   eboot.bin, sce_sys/, sce_module/, licenses/, unlock-all.txt, pc/ (empty but for a note)
set -euo pipefail
HERE=$(cd "$(dirname "$0")/.." && pwd)
source "$HERE/tools/pins.env"
VERSION=${1:?usage: tools/package-release.sh <version>}
SRC=$HERE/dist/$TITLE_ID
[ -f "$SRC/eboot.bin" ] || { echo "error: no title: run ./build.sh ps5 first" >&2; exit 1; }
OUT=$HERE/dist/OutRun2006-PS5-v$VERSION.zip
[ ! -e "$OUT" ] || { echo "error: $OUT exists already: remove it or choose another version" >&2; exit 1; }
STAGE=$(mktemp -d)
trap 'rm -rf "$STAGE"' EXIT
T=$STAGE/$TITLE_ID
mkdir -p "$T/pc"
# only these: dist/ also holds your game files, saves, settings and logs
cp "$SRC/eboot.bin" "$SRC/unlock-all.txt" "$T/"
cp -R "$SRC/sce_sys" "$SRC/sce_module" "$SRC/licenses" "$T/"
cat > "$T/pc/PUT_THE_GAME_FILES_HERE.txt" <<'TXT'
Copy everything in your installed OutRun 2006: Coast 2 Coast folder (the one with OR2006C2C.EXE) into this folder.
TXT
find "$STAGE" -name .DS_Store -delete
(cd "$STAGE" && zip -qr "$OUT" "$TITLE_ID")
echo "wrote $OUT ($(du -h "$OUT" | cut -f1))"
unzip -Z1 "$OUT"
