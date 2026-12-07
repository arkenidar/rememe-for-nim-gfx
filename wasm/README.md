# rememe — WASM build (additive)

The native build is unchanged (`nim c -r src/rememe.nim`). This folder adds a
WebAssembly build of the *same* source on top of the all-C nim-gfx stack
(SDL2 + Cairo + HarfBuzz/FreeType → `nim c --os:standalone -d:emscripten` → WASM).

    ./wasm/build.sh                            # -> wasm/rememe.js + wasm/rememe.wasm
    cd wasm && python3 -m http.server 8137     # -> http://localhost:8137/index.html
