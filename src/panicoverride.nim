# panicoverride.nim — required by `--os:standalone` (WASM builds only).
# Native builds don't use `--os:standalone`, so this file is simply ignored there.

proc rawoutput(msg: string) {.nimcall.} =
  discard

proc panic(msg: string) {.nimcall.} =
  discard
