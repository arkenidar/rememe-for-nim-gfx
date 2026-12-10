# Deploying rememe (WASM)

## URL (maintainer's deployment)

- <https://arkenidar.com/web/wasm/rememe/> — memory game

## Build & assemble (local)

    ./wasm/deploy.sh     # -> web/wasm/rememe/ (index.html + rememe.js + rememe.wasm)

Serve locally to eyeball before deploying:

    cd wasm && python3 -m http.server 8137   # -> http://localhost:8137/index.html

The font is embedded in `rememe.wasm` via `--embed-file`, so the deployable
folder is **3 files**.

## Deploy (optional)

Publishing is opt-in. Set `DEPLOY_HOST` to an rsync destination and the deploy
script pushes; otherwise it only stages locally:

    DEPLOY_HOST='user@host:/var/www/you/web/wasm/rememe/' ./wasm/deploy.sh

Or run the rsync directly:

    rsync -av web/wasm/rememe/ user@host:/var/www/you/web/wasm/rememe/

The full hub (which links `gfx/` + `rememe/`) is assembled by nim-gfx's
`wasm/deploy.sh`; rememe can also be deployed standalone with the command above.

## IMPORTANT: `.wasm` MIME type

The server MUST serve `.wasm` as `application/wasm`, or the browser refuses to
instantiate the module. Python's `http.server` does this by default.

- Nginx:  `types { application/wasm wasm; }`
- Apache: `AddType application/wasm .wasm`
