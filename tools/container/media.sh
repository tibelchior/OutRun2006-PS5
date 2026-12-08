#!/bin/bash
# PacBrew's libraries, and a VideoOut 120 Hz fix on this volume's own copy of RADV.
source "$(dirname "$0")/common.sh"
install_crt

if [ ! -f "$MEDIA/lib/libSDL2.a" ]; then
    log "PacBrew libraries"
    mkdir -p "$VOL/downloads" "$VOL/media"
    archive=$VOL/downloads/ps5-payload-dev-v0.40.2.tar.gz
    [ -f "$archive" ] || { curl -fL --retry 3 -sS "$PACBREW_URL" -o "$archive.part" && mv "$archive.part" "$archive"; }
    printf '%s  %s\n' "$PACBREW_SHA256" "$archive" | sha256sum -c -
    tar -xzf "$archive" --strip-components=2 -C "$VOL/media"
    test -f "$MEDIA/lib/libSDL2.a"
fi

# VideoOut keeps the 120 Hz mode it accepted. Measured before any buffer is registered, the
# vblank period can still read as the old mode (20.9 ms on a 4K 120 Hz television), so a long
# period alone no longer drops back to 60 Hz; a failed wait still does.
src=$VK/.deps/work/radv-src
build=$VK/.deps/work/radv-build-ps5-release
install=$VK/.deps/native/radv-release
wsi=$src/src/vulkan/wsi/wsi_common_videoout.c
if grep -q 'if (period == 0 || period > VIDEOOUT_HIGH_REFRESH_LIMIT_NS) {' "$wsi"; then
    log "RADV: trust an accepted 120 Hz mode"
    sed -i 's/if (period == 0 || period > VIDEOOUT_HIGH_REFRESH_LIMIT_NS) {/if (period == 0) {/' "$wsi"
    PATH="$VK/.deps/work/radv-clc-bin:$PATH" ninja -C "$build" src/amd/vulkan/libvulkan_radeon.a > "$VOL/radv-patch.log" 2>&1 ||
        { grep -E "error|FAILED" "$VOL/radv-patch.log" | head -20; exit 1; }
    cp "$build/src/amd/vulkan/libvulkan_radeon.a" "$install/lib/libvulkan_radeon.ps5.a"
fi
echo "media and driver ready"
