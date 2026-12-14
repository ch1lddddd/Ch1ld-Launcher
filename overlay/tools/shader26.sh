#!/bin/bash
# Minbcraft 26.4. Keep SPIR-V Tools C API objects referenced only by LWJGL.
set -euo pipefail
command -v ninja || brew install ninja
work=$(mktemp -d)
git clone --depth 1 --branch v2026.4 https://github.com/google/shaderc.git "$work/src"
python3 "$work/src/utils/git-sync-deps"
# MobileGlues carries another version of glslang. Keep each library's C++
# implementation private, especially the incompatible weak addSwizzle templates.
printf '%s\n' '_shaderc_*' '_spv*' '_glslang_*' > "$work/exports.txt"
cmake -S "$work/src" -B "$work/build" -G Ninja \
  -DCMAKE_SYSTEM_NAME=iOS -DCMAKE_OSX_ARCHITECTURES=arm64 \
  -DCMAKE_OSX_DEPLOYMENT_TARGET=16.0 -DCMAKE_BUILD_TYPE=Release \
  -DSHADERC_SKIP_TESTS=ON -DSHADERC_SKIP_EXAMPLES=ON \
  -DSHADERC_SKIP_COPYRIGHT_CHECK=ON -DSHADERC_ENABLE_WERROR_COMPILE=OFF \
  -DBUILD_SHARED_LIBS=OFF -DSPIRV_SKIP_EXECUTABLES=ON -DSPIRV_SKIP_TESTS=ON \
  -DCMAKE_SHARED_LINKER_FLAGS="-Wl,-exported_symbols_list,$work/exports.txt,-u,_spvSoftwareVersionString,-u,_spvReducerOptionsCreate,-u,_spvFuzzerOptionsCreate"
cmake --build "$work/build" --target shaderc_shared --parallel 4
mkdir -p depends/shader26
dst=depends/shader26/libshaderc.dylib
cp "$(find "$work/build" -type f -name 'libshaderc_shared*.dylib' -print -quit)" "$dst"
install_name_tool -id @rpath/libshaderc.dylib "$dst"
lipo "$dst" -verify_arch arm64
nm -gjU "$dst" > "$work/symbols"
if grep -F 'addSwizzle' "$work/symbols"; then
  echo "glslang templates must stay local to shaderc" >&2
  exit 1
fi
