# rememe.nim — entry point: window setup, input handling, main loop.
#
# Port of rememe's src/rememe.c to Nim, on the nim-gfx facade (SDL2 + Cairo +
# Pango). Build & run from the project root:
#
#   nim c -r src/rememe.nim
#
# (--smoke: render one frame, then exit — useful for headless checks.)

import std/os
import std/options

import gfx
import game
import render

proc main() =
  let (win, ren) = openWindow("rememe", DESKTOP_WIN_W, DESKTOP_WIN_H)
  let smoke = paramCount() >= 1 and paramStr(1) == "--smoke"
  setLogicalSize(ren, float(LOGICAL_W), float(LOGICAL_H))

  var running = true
  var last = ticks()

  while running:
    let now = ticks()
    var dt = float(now - last) / 1000.0
    last = now
    if dt > 0.1: dt = 0.1  # clamp big pauses (resume / first frame)

    while true:
      let maybe = pollEvent()
      if maybe.isNone:
        break
      let e = maybe.get
      case e.kind
      of evQuit:
        running = false
      of evKeyDown:
        case e.key
        of keyEscape:
          if screen == scrTitle: running = false
          else: screen = scrTitle
        of keyR:
          if screen == scrPlay or screen == scrWin: startGame(now)
        of keyEnter, keySpace:
          if screen == scrTitle or screen == scrWin: startGame(now)
        of keyLeft:
          if screen == scrTitle and rows > MIN_ROWS: dec rows
        of keyRight:
          if screen == scrTitle and rows < MAX_ROWS: inc rows
        else: discard
      of evMouseDown:
        if e.button == btnLeft: handleTap(e.mouseX, e.mouseY, now)
      of evFingerDown:
        handleTap(int(e.fingerX), int(e.fingerY), now)
      else: discard

    update(dt)
    frame(ren, now)
    present(ren)
    if smoke: running = false

  close(win, ren)
  shutdown()

main()
