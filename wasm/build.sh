#!/usr/bin/env sh
# Additive WASM build for rememe. The native build (`nim c -r src/rememe.nim`) is
# unchanged; this produces wasm/rememe.js + wasm/rememe.wasm, served by index.html.
set -e
cd "$(dirname "$0")/.."

FONT=wasm/DejaVuSans.ttf
if [ ! -f "$FONT" ]; then
  for src in /usr/share/fonts/truetype/dejavu/DejaVuSans.ttf \
             /usr/share/fonts/truetype/liberation/LiberationSans-Regular.ttf; do
    if [ -f "$src" ]; then cp "$src" "$FONT"; echo "copied font: $src"; break; fi
  done
fi
[ -f "$FONT" ] || { echo "error: no font found; copy one to $FONT" >&2; exit 1; }

nim c -f --os:standalone --cpu:wasm32 -d:emscripten --threads:off \
  "--passL:--embed-file=$FONT" \
  -o:wasm/rememe.js src/rememe.nim

echo "built wasm/rememe.js + wasm/rememe.wasm"
echo "serve:  cd wasm && python3 -m http.server 8137"
echo "open:   http://localhost:8137/index.html"
