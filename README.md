# rememe-for-nim-gfx

A tiny **memory game** — match pairs of revealed symbols — ported to **Nim** on
top of **[nim-gfx](https://github.com/arkenidar/nim-gfx)** (SDL2 + Cairo + HarfBuzz + FreeType). This is the Nim
version of [rememe](https://github.com/arkenidar/rememe).

**▶ Try it live (WASM, maintainer's deployment):** https://arkenidar.com/web/wasm/rememe/
— built from this repo with `./wasm/build.sh`.

Same game, same rules, now with a responsive layout that reflows to the window
size (no letterbox): flip cards to find pairs, with a flip animation and
title / play / win screens. Board sizes: 4×3, 4×4, 4×5, 4×6 (6–12 pairs;
default 4×4).

## Differences from the C version

- **No embedded assets.** Text is rendered with HarfBuzz + FreeType (via Cairo); the 12 card icons are
  drawn as tinted vector shapes (via a small `polygon` / `polyline` / `arc`
  addition to nim-gfx) instead of a compiled-in TTF + PNG sprite sheet.
- **No `scale.c` / no fixed canvas.** The UI is laid out with nim-gfx's
  `ui/layout` (a FOX-inspired hint/packer/matrix engine) and re-flows on
  resize, so it fills the window instead of letterboxing a fixed 480×800
  canvas.

## Controls

| Action | Input |
|---|---|
| Flip / tap / start | Mouse left click or touch |
| Board size (title) | ◀ ▶ buttons, or Left/Right arrows |
| Restart | `R` |
| Start / play again | `Enter` or `Space` |
| Back to title | `Esc` |
| Quit (title) | `Esc` |

## Build & run

Requires Nim ≥ 2.0 and the SDL2 / Cairo / HarfBuzz / FreeType dev libraries. Build from this
directory:

```sh
nim c -r src/rememe.nim
```

The only code dependency is the sibling [nim-gfx](https://github.com/arkenidar/nim-gfx)
library — clone it next to this repo. `config.nims` points at `../nim-gfx/src`,
so `import gfx` resolves without installing anything.

`--smoke` renders one frame and exits (useful for CI / headless checks):

```sh
SDL_VIDEODRIVER=dummy nim c -r src/rememe.nim --smoke
```

## Project layout

```
src/
  rememe.nim   # main loop + input (mirrors rememe.c)
  game.nim     # game state + logic (pure Nim, no gfx)
  render.nim   # text helpers + vector symbols + screens (mirrors render.c)
config.nims    # --path to ../nim-gfx/src
rememe.nimble  # package metadata
```

## License

[MIT](LICENSE)
