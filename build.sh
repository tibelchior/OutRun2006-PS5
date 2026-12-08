#!/bin/bash
# OutRun 2006: Coast 2 Coast for the PS5.
#   ./build.sh toolchain  once: RADV and signing tool into a Docker volume, then PacBrew's libraries
#   ./build.sh ps5        the title: dist/PPSA99808
#   ./build.sh package    add your game files to dist/PPSA99808/pc (GAME=<installed game folder>)
set -euo pipefail
HERE=$(cd "$(dirname "$0")" && pwd)
IMAGE=outrun2006-ps5-build
VOLUME=${BUILD_VOLUME:-outrun2006-ps5-build}
SEED=${SEED_VOLUME:-gt4ps5-build-data}   # a toolchain volume of another of the author's ports, copied if present
GAME=${GAME:-"$HERE/../../pc-source/OutRun-2006/work/game/OutRun 2006 Coast 2 Coast"}
in_volume() {
    docker image inspect $IMAGE > /dev/null 2>&1 || docker build -q -t $IMAGE "$HERE/docker" > /dev/null
    docker run --rm -v "$VOLUME":/build -v "$HERE":/work -e VOL=/build $IMAGE bash "/work/tools/container/$1.sh"
}
case ${1:-ps5} in
    toolchain)
        if ! docker volume inspect "$VOLUME" > /dev/null 2>&1 && docker volume inspect "$SEED" > /dev/null 2>&1; then
            echo "copying the toolchain from $SEED"
            docker run --rm -v "$SEED":/seed:ro -v "$VOLUME":/build alpine sh -c \
                'cd /seed && cp -a PS5_Vulkan PS5_Mesa PS5_PayloadSDK crt-x86 /build/'
        else
            in_volume toolchain
        fi
        in_volume media ;;
    ps5)
        mkdir -p "$HERE/dist"
        in_volume title ;;
    package)
        OUT=$HERE/dist/PPSA99808
        [ -f "$OUT/eboot.bin" ] || { echo "no title yet: run ./build.sh ps5 first" >&2; exit 1; }
        [ -f "$GAME/OR2006C2C.EXE" ] || { echo "no OR2006C2C.EXE in $GAME" >&2; exit 1; }
        # The port reads data only: the Windows programs, DLLs and the installer's extras stay behind.
        rsync -a --exclude .DS_Store --exclude '/OR2006C2C.rar' --exclude '/Config.exe' --exclude '/binkw32.dll' \
            --exclude '/SaveGame' "$GAME/" "$OUT/pc/"
        # the log (outrun2006.log) starts on, for testing; Options > Settings > LOG FILE turns it off
        [ -f "$OUT/options.ini" ] || echo "log_file=1" > "$OUT/options.ini"
        echo "done: copy $OUT to /data/homebrew/PPSA99808 on the console ($(du -sh "$OUT" | cut -f1))" ;;
    *) echo "unknown step '$1' (toolchain, ps5, package)" >&2; exit 1 ;;
esac
