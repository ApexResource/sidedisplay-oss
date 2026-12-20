#!/usr/bin/env bash
# Builds the minimal LGPL FFmpeg DLLs that SideDisplay ships (see SideDisplayWin/FFmpeg.targets).
#
# What is in it: only what the app uses.
#   avcodec  - encoders h264_nvenc, h264_qsv, h264_amf (no decoders, no software codecs)
#   avutil   - needed by avcodec and swscale (hwcontext d3d11va/dxva2/qsv for the encoders)
#   swscale  - Nv12Scaler
# No external libraries are linked except Intel libvpl (MIT, the QSV dispatcher, built here from source).
# NVIDIA and AMD support is header-only (nv-codec-headers, AMF headers; both MIT): the drivers are loaded at run time.
# Built with --enable-version3 (LGPLv3) and without --enable-gpl / --enable-nonfree.
#
# Where it runs: Linux or WSL (Ubuntu 24.04 or later), cross-compiling with MinGW-w64 GCC.
#   sudo apt-get install -y build-essential gcc-mingw-w64-x86-64 g++-mingw-w64-x86-64 nasm pkg-config cmake git curl xz-utils python3
#   (build-essential: FFmpeg also compiles small host tools with the native gcc.)
# Why not MSYS2/MSVC: the FFmpeg configure/make build is a POSIX one; a stock Ubuntu with distribution packages
# is the easiest environment to reproduce on any machine (WSL on Windows, a Linux CI runner, or a container).
#
# Usage: scripts/build-ffmpeg.sh <output dir>
#   Leaves <output dir>/ffmpeg-<version>-sidedisplay-win64-lgpl-shared.zip (bin/*.dll, LICENSE.txt, BUILD-INFO.txt)
#   and prints its SHA256. Sources are pinned by SHA256 (tarball) or git commit id.
#   The build is meant to be reproducible: the same sources and the same compiler give the same DLLs.

set -euo pipefail
# Fixed timestamps for reproducible output: binutils strip/objcopy write SOURCE_DATE_EPOCH (otherwise the current time)
# into the PE header, and the zip uses the same date.
export SOURCE_DATE_EPOCH=946684800   # 2000-01-01 00:00:00 UTC

FFMPEG_VERSION=8.1.4
FFMPEG_URL="https://ffmpeg.org/releases/ffmpeg-${FFMPEG_VERSION}.tar.xz"
FFMPEG_SHA256=8155bdaf6640bfcec206d543a152832d1737a225eb64edf7d9e4f912f0f04bac

# Same commits as BtbN/FFmpeg-Builds 451e14d6 (the previous prebuilt DLLs) uses for FFmpeg 8.1.
NVCODEC_REPO=https://github.com/FFmpeg/nv-codec-headers.git
NVCODEC_COMMIT=ced4f8eba3ba5dd431932cba17928f0dffdaeb2b   # sdk/13.0
AMF_REPO=https://github.com/GPUOpen-LibrariesAndSDKs/AMF.git
AMF_COMMIT=57ee0cfb0e1a08d9041f77435653794c1b012be0
VPL_REPO=https://github.com/intel/libvpl.git
VPL_COMMIT=412c5cffe3022d5ebb8a955c3b30afe7bd2e3929

CROSS=x86_64-w64-mingw32
NAME="ffmpeg-${FFMPEG_VERSION}-sidedisplay-win64-lgpl-shared"

OUT=$(realpath -m "${1:?usage: $0 <output dir>}")
# FFmpeg configure refuses out-of-tree builds in a path with spaces (e.g. /mnt/c/Users/First Last),
# so the build runs in a work folder and only the zip goes to <output dir>. KEEP_WORK=1 keeps it.
# The path is fixed (not mktemp) because it ends up in the configure line that avcodec embeds: a random path
# would change the DLLs on every build.
WORK=/tmp/sdw-ffmpeg-build
rm -rf "$WORK" && mkdir -p "$WORK"
[[ -n "${KEEP_WORK:-}" ]] || trap 'rm -rf "$WORK"' EXIT
PREFIX="$WORK/prefix"          # headers and static libvpl
STAGE="$WORK/stage/$NAME"      # what goes into the zip
JOBS=$(nproc)

for tool in ${CROSS}-gcc ${CROSS}-g++ make nasm pkg-config cmake git curl xz python3; do
    command -v "$tool" >/dev/null || { echo "missing: $tool (see the apt-get line at the top of this script)" >&2; exit 1; }
done
echo '#include <ctype.h>' | gcc -E - >/dev/null 2>&1 \
    || { echo "missing: native C headers (install build-essential)" >&2; exit 1; }

mkdir -p "$OUT" "$PREFIX" "$STAGE/bin"
cd "$WORK"

# git checkout of one commit; the commit id itself is the integrity check.
fetch_commit() { # repo commit dir [sparse path]
    git init -q "$3"
    git -C "$3" remote add origin "$1"
    if [[ -n "${4:-}" ]]; then
        git -C "$3" sparse-checkout set --no-cone "$4"
        git -C "$3" fetch -q --depth 1 --filter=blob:none origin "$2"
    else
        git -C "$3" fetch -q --depth 1 origin "$2"
    fi
    git -C "$3" -c advice.detachedHead=false checkout -q FETCH_HEAD
    [[ "$(git -C "$3" rev-parse HEAD)" == "$2" ]] || { echo "commit mismatch in $3" >&2; exit 1; }
}

echo "== sources"
curl -fsSL -o ffmpeg.tar.xz "$FFMPEG_URL"
echo "$FFMPEG_SHA256  ffmpeg.tar.xz" | sha256sum -c -
tar -xf ffmpeg.tar.xz
fetch_commit "$NVCODEC_REPO" "$NVCODEC_COMMIT" nv-codec-headers
fetch_commit "$AMF_REPO" "$AMF_COMMIT" amf "/amf/public/include/"
fetch_commit "$VPL_REPO" "$VPL_COMMIT" libvpl

echo "== nv-codec-headers"
make -C nv-codec-headers PREFIX="$PREFIX" install >/dev/null

echo "== AMF headers"
mkdir -p "$PREFIX/include"
cp -r amf/amf/public/include "$PREFIX/include/AMF"

echo "== libvpl (static dispatcher)"
# Same fix as BtbN: the dispatcher assumes MSVC when _MSC_VER is undefined.
sed -i 's/^#if _MSC_VER < 1400$/#if defined(_MSC_VER) \&\& _MSC_VER < 1400/' libvpl/libvpl/src/windows/mfx_dispatcher_defs.h
cmake -S libvpl -B libvpl/build -DCMAKE_SYSTEM_NAME=Windows -DCMAKE_SYSTEM_PROCESSOR=x86_64 \
    -DCMAKE_C_COMPILER=${CROSS}-gcc -DCMAKE_CXX_COMPILER=${CROSS}-g++ -DCMAKE_RC_COMPILER=${CROSS}-windres \
    -DCMAKE_BUILD_TYPE=Release -DCMAKE_INSTALL_PREFIX="$PREFIX" -DCMAKE_INSTALL_LIBDIR=lib \
    -DBUILD_SHARED_LIBS=OFF -DBUILD_TESTS=OFF >/dev/null
cmake --build libvpl/build -j "$JOBS" >/dev/null
cmake --install libvpl/build >/dev/null
# The dispatcher is C++; link its runtime statically into avcodec (see --extra-ldflags).
echo "Libs.private: -lstdc++" >> "$PREFIX/lib/pkgconfig/vpl.pc"

echo "== FFmpeg ${FFMPEG_VERSION}"
CONFIGURE=(
    --prefix="$WORK/install"
    --cross-prefix=${CROSS}- --arch=x86_64 --target-os=mingw32
    --pkg-config=pkg-config --pkg-config-flags=--static
    --enable-version3 --enable-shared --disable-static --disable-debug
    --disable-autodetect --disable-everything
    --disable-programs --disable-doc --disable-network
    --disable-avdevice --disable-avformat --disable-avfilter --disable-swresample
    --enable-w32threads --enable-d3d11va --enable-dxva2
    --enable-ffnvcodec --enable-nvenc --enable-amf --enable-libvpl
    --enable-encoder=h264_nvenc,h264_qsv,h264_amf
    --extra-cflags="-I$PREFIX/include"
    --extra-ldflags="-L$PREFIX/lib -static-libgcc -static-libstdc++ -Wl,--no-insert-timestamp"
    --extra-version=sidedisplay
)
mkdir ffbuild && cd ffbuild
PKG_CONFIG_LIBDIR="$PREFIX/lib/pkgconfig" PKG_CONFIG_PATH="" \
    ../ffmpeg-${FFMPEG_VERSION}/configure "${CONFIGURE[@]}" > configure.log || { tail -40 ffbuild/config.log; exit 1; }
make -j "$JOBS" >/dev/null
make install >/dev/null
cd "$WORK"

echo "== package"
cp install/bin/avcodec-*.dll install/bin/avutil-*.dll install/bin/swscale-*.dll "$STAGE/bin/"
${CROSS}-strip --strip-unneeded "$STAGE"/bin/*.dll
cp ffmpeg-${FFMPEG_VERSION}/COPYING.LGPLv3 "$STAGE/LICENSE.txt"

# Only Windows system DLLs and our own may be imported (no libstdc++/libgcc/winpthread DLLs).
for dll in "$STAGE"/bin/*.dll; do
    bad=$(${CROSS}-objdump -p "$dll" | awk '/DLL Name:/ {print $3}' \
          | grep -viE '^(avcodec|avutil|swscale)-[0-9]+\.dll$|^(kernel32|user32|advapi32|ole32|oleaut32|bcrypt|ws2_32|shell32|gdi32|dxgi|d3d11|d3d9|dxva2|msvcrt|ucrtbase|api-ms-win-.*)\.dll$' || true)
    [[ -z "$bad" ]] || { echo "unexpected import in $(basename "$dll"): $bad" >&2; exit 1; }
done

{
    echo "SideDisplay minimal FFmpeg build"
    echo "FFmpeg:          ${FFMPEG_VERSION} (${FFMPEG_URL}, sha256 ${FFMPEG_SHA256})"
    echo "nv-codec-headers: ${NVCODEC_REPO} ${NVCODEC_COMMIT} (MIT, headers only)"
    echo "AMF headers:      ${AMF_REPO} ${AMF_COMMIT} (MIT, headers only)"
    echo "libvpl:           ${VPL_REPO} ${VPL_COMMIT} (MIT, static dispatcher)"
    echo "Compiler:         $(${CROSS}-gcc --version | head -1)"
    echo "Build host:       $(. /etc/os-release && echo "$PRETTY_NAME")"
    echo "Build script:     scripts/build-ffmpeg.sh"
    echo
    echo "configure line (as reported by avcodec):"
    grep -a -o -m1 -- '--prefix=[^"]*' ffbuild/config.h | head -1 || true
} > "$STAGE/BUILD-INFO.txt"

# Deterministic zip: fixed dates, file order and permissions, no extra fields (cmake/libarchive adds atime/ctime).
rm -f "$OUT/$NAME.zip"
python3 - "$WORK/stage" "$NAME" "$OUT/$NAME.zip" <<'PY'
import os, sys, zipfile
stage, name, out = sys.argv[1:]
files = sorted(os.path.relpath(os.path.join(d, f), stage).replace(os.sep, "/")
               for d, _, fs in os.walk(os.path.join(stage, name)) for f in fs)
with zipfile.ZipFile(out, "w", zipfile.ZIP_DEFLATED, compresslevel=9) as z:
    for f in files:
        info = zipfile.ZipInfo(f, date_time=(2000, 1, 1, 0, 0, 0))
        info.external_attr = 0o644 << 16
        info.compress_type = zipfile.ZIP_DEFLATED
        with open(os.path.join(stage, f), "rb") as fh:
            z.writestr(info, fh.read())
PY

echo
sha256sum "$STAGE"/bin/*.dll | sed "s|$STAGE/||"
echo "zip: $OUT/$NAME.zip"
sha256sum "$OUT/$NAME.zip" | awk '{print "sha256: " $1}'
