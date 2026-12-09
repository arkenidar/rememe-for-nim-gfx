#!/usr/bin/env sh
# Build rememe's WASM and assemble a deployable staging tree, then print the
# rsync command to publish it. (Does NOT deploy — run the printed command.)
#
#   ./wasm/deploy.sh
set -e
cd "$(dirname "$0")/.."

./wasm/build.sh

OUT="web/wasm/rememe"
mkdir -p "$OUT"
cp wasm/index.html  "$OUT/index.html"
cp wasm/rememe.js   "$OUT/rememe.js"
cp wasm/rememe.wasm "$OUT/rememe.wasm"

echo "staging: $OUT"
echo "deploy:  rsync -av $OUT/ USER@contabo2:/var/www/arkenidar.com/web/wasm/rememe/"
