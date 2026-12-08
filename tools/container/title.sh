#!/bin/bash
# Compiles the game for the PS5, links it with RADV and writes the title to /work/dist.
source "$(dirname "$0")/common.sh"
install_crt
SDK=$VK/.deps/native/ps5-payload-sdk
RADV=$VK/.deps/native/radv-release
native=$VK/tooling/native
tool=$VK/build/host/ps5-native-tool
W=$OUT/title-work
archive=$OUT/cmake
mkdir -p "$W/stubs" "$W/obj" "$OUT/logs"
for f in "$RADV/lib/libvulkan_radeon.ps5.a" "$tool" "$VK/runtime/libc.prx" "$MEDIA/lib/libSDL2.a"; do
    [ -e "$f" ] || { echo "missing $f" >&2; exit 2; }
done
export PS5_PAYLOAD_SDK="$SDK"
cc() { sh "$VK/tooling/prospero-clang18" "$@"; }

log "game and renderer"
# FSR stays off: it needs AMD's SDK sources, and this title renders at native resolution.
"$SDK/bin/prospero-cmake" -S /work/ps5/title -B "$archive" -G Ninja \
    -DCMAKE_BUILD_TYPE=Release -DOR2_PS5_VULKAN=ON -DOR2_PS5_NATIVE_ARCHIVE=ON \
    -DOR2_PS5_RADV_ROOT="$RADV" -DOR2_PS5_MEDIA_ROOT="$MEDIA" -DOR2_PS5_FSR=OFF > "$OUT/logs/cmake.log" 2>&1 ||
    { tail -30 "$OUT/logs/cmake.log"; exit 1; }
cmake --build "$archive" -j "${JOBS:-8}" > "$OUT/logs/build.log" 2>&1 ||
    { grep -E -m 30 'error|FAILED' "$OUT/logs/build.log"; echo "see $OUT/logs/build.log" >&2; exit 1; }

log "title entry"
cc -std=c++20 -O2 -DOR2_PS5_VULKAN=1 -I/work/src -ffunction-sections -fdata-sections -c /work/ps5/source/native_entry.cpp -o "$W/obj/main.o"
cc -std=c++20 -O2 -fno-exceptions -fno-rtti -c "$native/app_crt.cpp" -o "$W/obj/app_crt.o"
cc -std=c++20 -O2 -fno-exceptions -fno-rtti -c "$native/app_cpp_runtime.cpp" -o "$W/obj/app_cpp_runtime.o"
cc -std=c11 -O2 -c /work/ps5/source/vk_native_media.c -o "$W/obj/media.o"
cc -std=gnu11 -O2 -Wall -c /work/ps5/source/ps5_title_compat.c -o "$W/obj/compat.o"
for spec in 'libSceAgc agc_canary_link_stub' 'libSceAgcDriver agc_driver_canary_link_stub'; do
    read -r library source <<< "$spec"
    cc -std=c11 -O2 -fPIC -c "$VK/vendor/ps5/sdk/stubs/$source.c" -o "$W/$library.o"
    "$SDK/bin/prospero-lld" --shared -soname "$library.prx" -o "$W/stubs/$library.so" "$W/$library.o"
done

log "link"
source "$VK/tools/radv-link.sh"
radv_link_recipe "$VK" "$SDK" "$RADV/lib/libvulkan_radeon.ps5.a" || exit 2
radv_link_flags+=(--wrap=sceVideoOutSubmitFlip
    --defsym=_setjmp=or2_ps5_setjmp --defsym=_longjmp=or2_ps5_longjmp
    --defsym=___mb_cur_max=or2_ps5_mb_cur_max --defsym=sendmmsg=or2_ps5_sendmmsg --defsym=recvmmsg=or2_ps5_recvmmsg)
# The converter refuses title exports, including these compatibility aliases.
printf '{ local: _setjmp; _longjmp; ___mb_cur_max; sendmmsg; recvmmsg; isatty; mkstemp; readlink; link; symlink; pathconf; strcasestr; strdup; strndup; vasprintf; asprintf; gethostbyname; getnameinfo; gai_strerror; };\n' > "$W/media-local.map"
LIBS=()
# RADV's archive already contains zlib.
for library in SDL2 avformat avcodec swscale swresample avutil vorbisfile vorbis ogg bz2 lzma iconv x264 ssl crypto samplerate; do
    LIBS+=("$MEDIA/lib/lib$library.a")
done
# Optional ELF-payload loader hooks have checked fallbacks in native titles.
mkdir -p "$W/ld"
cp "$native/ps5-pie.ld" "$W/ld/ps5-pie.ld"
cp "$VK/tooling/psbc/ps5-pie-unwind.ld" "$W/ld/ps5-pie-unwind.ld"
echo '__dlopen = 0; __dlsym = 0; __dladdr = 0; __dlclose = 0; __dlerror = 0; kernel_mprotect = 0;' >> "$W/ld/ps5-pie-unwind.ld"
link() {
    "$SDK/bin/prospero-lld" -T "$W/ld/ps5-pie-unwind.ld" -L "$W/ld" --eh-frame-hdr \
        "${radv_link_flags[@]}" "${wraps[@]}" --version-script "$native/app-symbols.map" \
        --version-script "$W/media-local.map" --exclude-libs=ALL -e _start -o "$W/llvm-pie.elf" \
        "$W"/obj/*.o "${thunks[@]}" "$W/stubs/libSceAgc.so" "$W/stubs/libSceAgcDriver.so" \
        --start-group "$archive/libOutRun2006-PS5.a" "$archive/liboutrun_ps5_engine.a" "${LIBS[@]}" --end-group \
        "${radv_link_inputs[@]}" --as-needed "$SDK"/target/lib/*.so > "$OUT/logs/link.log" 2>&1 ||
        { grep -E -A3 'undefined|error|duplicate' "$OUT/logs/link.log" | head -60; echo "see $OUT/logs/link.log" >&2; exit 1; }
}
# The console's loader takes only RELATIVE and GLOB_DAT relocations, but a pointer to an imported
# function kept in data is neither. Those functions are wrapped by a jump of our own.
refused() { llvm-readelf -rW "$W/llvm-pie.elf" | awk '$3 ~ /^R_X86_64_/ && $3 !~ /RELATIVE|GLOB_DAT|JUMP_SLOT/ { print $5 }' | sort -u; }
wraps=() thunks=()
link
names=$(refused)
if [ -n "$names" ]; then
    echo "wrapping imported functions: $(echo $names)"
    {
        echo '.text'
        for n in $names; do printf '.globl __wrap_%s\n.type __wrap_%s, @function\n__wrap_%s:\n    jmpq *__real_%s@GOTPCREL(%%rip)\n' "$n" "$n" "$n" "$n"; done
    } > "$W/thunks.s"
    "$SDK/bin/prospero-clang" -c "$W/thunks.s" -o "$W/thunks.o"
    { printf '{\n    local:\n'; for n in $names; do printf '        __wrap_%s;\n' "$n"; done; printf '};\n'; } > "$W/thunks.map"
    for n in $names; do wraps+=("--wrap=$n"); done
    wraps+=(--version-script "$W/thunks.map")
    thunks=("$W/thunks.o")
    link
fi

log "imports no module exports"
null_imports=$(comm -23 \
    <("$SDK/bin/llvm-nm" -D --undefined-only "$W/llvm-pie.elf" | awk '$1 == "U" { sub(/@.*/, "", $2); print $2 }' | sort -u) \
    <(for library in "$SDK"/target/lib/*.so "$W"/stubs/*.so; do
        case ${library##*/} in libkernel_sys.so | libScePosixForWebKit.so) continue ;; esac
        "$SDK/bin/llvm-nm" -D --defined-only "$library" 2>/dev/null | awk '{ print $NF }'
    done | sort -u))
[ -z "$null_imports" ] || { echo "imports no title module exports (null at run time): $(echo $null_imports)" >&2; exit 1; }
if [ -n "$(refused)" ]; then
    echo "relocations the console's loader refuses: $(echo $(refused))" >&2
    exit 1
fi

log "convert and sign"
"$tool" link --in "$W/llvm-pie.elf" --out "$W/eboot.elf" \
    --stub-dir "$SDK/target/lib" --stub "$W/stubs/libSceAgc.so" --stub "$W/stubs/libSceAgcDriver.so" \
    --module-sdk 0x02000009 --companion-sdk 0x08050001 --file-name eboot.elf > "$OUT/logs/tool-link.log" 2>&1 ||
    { tail -20 "$OUT/logs/tool-link.log"; exit 1; }
app=$W/$TITLE_ID
rm -rf "$app"; mkdir -p "$app/sce_sys" "$app/sce_module" "$app/licenses"
"$tool" self --sign --in "$W/eboot.elf" --out "$app/eboot.bin" --magic 0x1D3D154F > "$OUT/logs/tool-sign.log" 2>&1
"$tool" self --inspect --file "$app/eboot.bin" > /dev/null
python3 - "$VK/sce_sys/param-radv.json" "$app/sce_sys/param.json" "$TITLE_ID" "$TITLE_NAME" <<'PY'
import json, sys
source, destination, title, name = sys.argv[1:5]
param = json.load(open(source))
param.update(titleId=title, conceptId=title[-5:], contentId=f'UP9000-{title}_00-OUTRUNPS5HB00001')
# 120 Hz output: 0x40 asks VideoOut for its high-frame-rate mode, 0x40000 keeps the system's VRR.
param['attribute3'] = param.get('attribute3', 0) | 0x40 | 0x40000
param['localizedParameters']['en-US']['titleName'] = name
with open(destination, 'w') as f:
    json.dump(param, f, indent=2)
    f.write('\n')
PY
(cd "$VK" && bash tools/prepare-assets.sh --icon /work/art/icon.png --background /work/art/wallpaper.png \
    --output-directory "$app/sce_sys") > "$OUT/logs/art.log" 2>&1 || { tail -20 "$OUT/logs/art.log"; exit 1; }
rm -f "$app/sce_sys/background-source.png" "$app/sce_sys/launch-background-source.png"
(cd "$VK/runtime" && sha256sum --check --strict --quiet libc.prx.sha256)
cp "$VK/runtime/libc.prx" "$app/sce_module/libc.prx"
cp "$VK/LICENSE" "$app/licenses/PS5_Vulkan-LICENSE"
cp "$VOL/PS5_Mesa/docs/license.rst" "$app/licenses/Mesa-license.rst"
cp "$VOL/PS5_PayloadSDK/LICENSE" "$app/licenses/PS5-platform-LICENSE"
cp /work/LICENSE /work/THIRD_PARTY_NOTICES.md /work/NOTICE.md "$app/licenses/"
cp "$MEDIA/share/licenses/SDL2/LICENSE.txt" "$app/licenses/SDL2.txt"
cp /work/assets/enhancements/fonts/OFL.txt "$app/licenses/OutRun-font-OFL.txt"
cp /work/ps5/unlock-all.txt "$app/"
# only the title files are replaced: game data packaged next to them stays
mkdir -p "/work/dist/$TITLE_ID" && cp -R "$app"/. "/work/dist/$TITLE_ID/"
cp "$W/llvm-pie.elf" /work/dist/llvm-pie.elf    # for looking up crash addresses
echo "title: dist/$TITLE_ID ($(stat -c %s "$app/eboot.bin") bytes)"
