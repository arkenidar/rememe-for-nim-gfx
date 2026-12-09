# rememe.nim — entry point: window setup, input handling, main loop.
#
# Port of rememe's src/rememe.c to Nim, on the nim-gfx facade (SDL2 + Cairo +
# HarfBuzz/FreeType). Build & run from the project root:
#
#   nim c -r src/rememe.nim
#
# (--smoke: render one frame, then exit — useful for headless checks.)
#
# WASM (additive):  ./wasm/build.sh  — the same loop runs through Emscripten's
# `emscripten_set_main_loop` (browser rAF) instead of the native `while` loop.

import std/os
import std/options

import gfx
import game
import render

when defined(emscripten):
  type EmCallbackFunc = proc() {.cdecl.}
  proc emscripten_set_main_loop(callback: EmCallbackFunc; fps: cint; simulateInfiniteLoop: cint) {.importc, cdecl.}

var
  gWin: Window
  gRen: Renderer
  gRunning = false
  gLast = 0

proc step() {.cdecl.} =
  let now = ticks()
  var dt = float(now - gLast) / 1000.0
  gLast = now
  if dt > 0.1: dt = 0.1  # clamp big pauses (resume / first frame)

  while true:
    let maybe = pollEvent()
    if maybe.isNone:
      break
    let e = maybe.get
    case e.kind
    of evQuit:
      gRunning = false
    of evKeyDown:
      case e.key
      of keyEscape:
        if screen == scrTitle: gRunning = false
        else: screen = scrTitle
      of keyR:
        if screen == scrPlay or screen == scrWin: startGame(now)
      of keyEnter, keySpace:
        if screen == scrTitle or screen == scrWin: startGame(now)
      of keyLeft:
        if screen == scrTitle: changeRows(-1)
      of keyRight:
        if screen == scrTitle: changeRows(1)
      else: discard
    of evMouseDown:
      if e.button == btnLeft: handleTap(float(e.mouseX), float(e.mouseY), now)
    of evFingerDown:
      handleTap(e.fingerX, e.fingerY, now)
    of evResize:
      let (ww, wh) = windowSize(gWin)
      relayout(float(ww), float(wh))
    else: discard

  update(dt)
  frame(gRen, now)
  present(gRen)

proc main() =
  let (win, ren) = openWindow("rememe", DESKTOP_WIN_W, DESKTOP_WIN_H)
  gWin = win
  gRen = ren
  buildLayout()
  let (ww, wh) = windowSize(win)
  relayout(float(ww), float(wh))
  gRunning = true
  gLast = ticks()

  when defined(emscripten):
    emscripten_set_main_loop(step, 0, 1)  # 0 fps = browser rAF; loop forever
  else:
    let smoke = paramCount() >= 1 and paramStr(1) == "--smoke"
    while gRunning:
      step()
      if smoke: gRunning = false
    close(gWin, gRen)
    shutdown()

main()
