#!/bin/sh
# Build libs/_mogstocker.dll: the glue in MogStockerModule.cpp plus the whole nui library, one static
# 32-bit DLL. Needs a 32-bit MinGW-w64 g++ (on Windows: MSYS2, package mingw-w64-i686-gcc).
#
#   sh plugin/build.sh                    -> libs/_mogstocker.dll
#   NUI_GXX=<g++> sh plugin/build.sh      pick the compiler
#   NUI_OUT=<path> sh plugin/build.sh     build somewhere else (the game locks a loaded DLL: build to
#                                         another path, unload the addon, then copy it over)
set -e
cd "$(dirname "$0")"
GXX="${NUI_GXX:-i686-w64-mingw32-g++}"
OUT="${NUI_OUT:-../libs/_mogstocker.dll}"
SRC=nui
mkdir -p "$(dirname "$OUT")"
"$GXX" -std=c++17 -O2 -m32 -shared -Wall -Wextra -I"$SRC" \
    MogStockerModule.cpp "$SRC"/*.cpp exports.def \
    -o "$OUT" -s -static -static-libgcc -static-libstdc++
echo "built $OUT"
