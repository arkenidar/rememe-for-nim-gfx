#!/usr/bin/env sh
# Build rememe's WASM and assemble a deployable staging tree.
# Publishing is OPT-IN: set DEPLOY_HOST to an rsync destination to also push.
#
#   ./wasm/deploy.sh                                      # build + stage only
#   DEPLOY_HOST='user@host:/var/www/you/web/wasm/rememe/' ./wasm/deploy.sh
set -e
cd "$(dirname "$0")/.."

./wasm/build.sh

OUT="web/wasm/rememe"
mkdir -p "$OUT"
cp wasm/index.html  "$OUT/index.html"
cp wasm/rememe.js   "$OUT/rememe.js"
cp wasm/rememe.wasm "$OUT/rememe.wasm"

echo "staging: $OUT"
if [ -n "$DEPLOY_HOST" ]; then
  rsync -av "$OUT/" "$DEPLOY_HOST"
else
  echo "publish (optional): DEPLOY_HOST='user@host:/var/www/you/web/wasm/rememe/' ./wasm/deploy.sh"
fi
