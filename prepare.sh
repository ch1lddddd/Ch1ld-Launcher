#!/bin/bash
set -euo pipefail
test ! -e client
git init -q client
git -C client fetch --depth 1 https://github.com/zodiuss/Amethyst.git d9d478d5e99e307da86abe890ad78dceca71e5d5
git -C client checkout --detach FETCH_HEAD
git -C client submodule update --init
cp -R overlay/. client/
cd client
node tools/mark.cjs
node tools/dusk.cjs
