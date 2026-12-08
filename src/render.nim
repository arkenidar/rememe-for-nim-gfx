# render.nim — all drawing for rememe (text via HarfBuzz + FreeType, symbols via vector shapes).
#
# Port of rememe's src/render.c to Nim, on the nim-gfx facade. Text uses
# HarfBuzz + FreeType (drawText / textSize); the 12 card icons are drawn as tinted vector
# shapes instead of a PNG sprite sheet, so there are no embedded assets.

import std/math

import game
import gfx

# --- colours (same palette as the C version) --------------------------------

let
  cBg = rgb(0x1B, 0x1F, 0x2E)          # deep navy
  cHudText = rgb(0xED, 0xEE, 0xF5)
  cMuted = rgb(0x8A, 0x90, 0xA8)
  cAccent = rgb(0x6E, 0x8B, 0xFF)      # buttons
  cCardBack = rgb(0x4A, 0x55, 0x7E)    # slate
  cCardEdge = rgb(0x9E, 0xA9, 0xD6)
  cFace = rgb(0xF4, 0xF5, 0xF9)
  cFaceBorder = rgb(0xC6, 0xCB, 0xDC)
  cMatch = rgb(0x3B, 0xC8, 0x6A)       # green

# one colour per symbol (indexed by symbol id, 0..11)
let symColors = [
  rgb(0xE0, 0x3A, 0x3A), # 0  star / red
  rgb(0xE0, 0x2A, 0x6A), # 1  heart / crimson
  rgb(0xF0, 0xC0, 0x20), # 2  diamond / yellow
  rgb(0x3A, 0xC0, 0x50), # 3  circle / green
  rgb(0x20, 0xA0, 0xD0), # 4  triangle / cyan
  rgb(0x3A, 0x6A, 0xE0), # 5  square / blue
  rgb(0x7A, 0x3A, 0xE0), # 6  X / purple
  rgb(0xE0, 0x7A, 0x2A), # 7  plus / orange
  rgb(0x20, 0xB0, 0xA0), # 8  arrow up / teal
  rgb(0xC0, 0x60, 0x20), # 9  arrow down / brown
  rgb(0xE0, 0xD0, 0x30), # 10 bolt / gold
  rgb(0x90, 0x90, 0xE0), # 11 smiley / lavender
]

# --- small drawing primitives ------------------------------------------------

proc fillRectI(ren: Renderer; r: Rect; c: Color) =
  fillRect(ren, float(r.x), float(r.y), float(r.w), float(r.h), c)

proc fillBordered(ren: Renderer; r: Rect; bc, fill: Color; t: int) =
  fillRectI(ren, r, bc)
  var inner = Rect(x: r.x + t, y: r.y + t, w: r.w - 2 * t, h: r.h - 2 * t)
  if inner.w < 1: inner.w = 1
  if inner.h < 1: inner.h = 1
  fillRectI(ren, inner, fill)

proc hline(ren: Renderer; y: int; c: Color) =
  fillRect(ren, 0.0, float(y), float(LOGICAL_W), 2.0, c)

# --- text helpers ------------------------------------------------------------

proc textW(ren: Renderer; text: string; px: float): int =
  textSize(ren, text, px)[0]

proc drawTextCentered(ren: Renderer; text: string; y: float; px: float; c: Color) =
  let w = textW(ren, text, px)
  drawText(ren, float(LOGICAL_W - w) / 2.0, y, text, c, px)

proc drawCharCentered(ren: Renderer; ch: char; r: Rect; px: float; c: Color) =
  let s = $ch
  let w = textW(ren, s, px)
  let h = int(px)
  drawText(ren, float(r.x + (r.w - w) div 2), float(r.y + (r.h - h) div 2), s, c, px)

proc drawButton(ren: Renderer; r: Rect; label: string; px: float) =
  fillBordered(ren, r, cHudText, cAccent, 3)
  let w = textW(ren, label, px)
  let h = int(px)
  drawText(ren, float(r.x + (r.w - w) div 2), float(r.y + (r.h - h) div 2), label, cHudText, px)

# --- symbols (vector replacements for the PNG sprite sheet) ------------------

proc drawStar(ren: Renderer; cx, cy, s: float; c: Color) =
  let outer = s * 0.46
  let inner = s * 0.20
  var pts: array[10, (float, float)]
  for i in 0 ..< 10:
    let r = if i mod 2 == 0: outer else: inner
    let a = -PI / 2.0 + float(i) * PI / 5.0
    pts[i] = (cx + r * cos(a), cy + r * sin(a))
  polygon(ren, pts, c)

proc drawHeart(ren: Renderer; cx, cy, s: float; c: Color) =
  ## A single closed, filled heart path: two semicircular arcs (the top lobes)
  ## joined by two straight lines that meet at the bottom point.
  let w = s * 0.25            # lobe radius (heart half-width = 2w)
  let lobeY = cy - s * 0.10   # baseline the two lobes sit on
  let tipY = cy + s * 0.42    # bottom point
  moveTo(ren, cx, tipY)
  lineTo(ren, cx - 2.0 * w, lobeY)
  arcTo(ren, cx - w, lobeY, w, PI, 2.0 * PI)   # left lobe (upper semicircle)
  arcTo(ren, cx + w, lobeY, w, PI, 2.0 * PI)   # right lobe
  lineTo(ren, cx, tipY)
  closePath(ren)
  fillPath(ren, c)

proc drawDiamond(ren: Renderer; cx, cy, s: float; c: Color) =
  let d = s * 0.44
  polygon(ren, [(cx, cy - d), (cx + d, cy), (cx, cy + d), (cx - d, cy)], c)

proc drawTriangle(ren: Renderer; cx, cy, s: float; c: Color) =
  let d = s * 0.44
  polygon(ren, [(cx, cy - d), (cx + d, cy + d * 0.9), (cx - d, cy + d * 0.9)], c)

proc drawSquare(ren: Renderer; cx, cy, s: float; c: Color) =
  let d = s * 0.38
  fillRect(ren, cx - d, cy - d, 2.0 * d, 2.0 * d, c)

proc drawX(ren: Renderer; cx, cy, s: float; c: Color) =
  let d = s * 0.38
  let w = s * 0.13
  polyline(ren, [(cx - d, cy - d), (cx + d, cy + d)], c, w)
  polyline(ren, [(cx - d, cy + d), (cx + d, cy - d)], c, w)

proc drawPlus(ren: Renderer; cx, cy, s: float; c: Color) =
  let t = s * 0.13
  let d = s * 0.40
  fillRect(ren, cx - d, cy - t, 2.0 * d, 2.0 * t, c)
  fillRect(ren, cx - t, cy - d, 2.0 * t, 2.0 * d, c)

proc drawArrowUp(ren: Renderer; cx, cy, s: float; c: Color) =
  let head = s * 0.42
  let halfW = s * 0.28
  polygon(ren, [(cx, cy - head), (cx + halfW, cy), (cx - halfW, cy)], c)
  fillRect(ren, cx - s * 0.10, cy, s * 0.20, s * 0.40, c)

proc drawArrowDown(ren: Renderer; cx, cy, s: float; c: Color) =
  let head = s * 0.42
  let halfW = s * 0.28
  polygon(ren, [(cx, cy + head), (cx + halfW, cy), (cx - halfW, cy)], c)
  fillRect(ren, cx - s * 0.10, cy - s * 0.40, s * 0.20, s * 0.40, c)

proc drawBolt(ren: Renderer; cx, cy, s: float; c: Color) =
  polygon(ren, [
    (cx + s * 0.08, cy - s * 0.45),
    (cx - s * 0.28, cy + s * 0.05),
    (cx - s * 0.02, cy + s * 0.05),
    (cx - s * 0.08, cy + s * 0.45),
    (cx + s * 0.28, cy - s * 0.05),
    (cx + s * 0.02, cy - s * 0.05),
  ], c)

proc drawSmiley(ren: Renderer; cx, cy, s: float; c: Color) =
  let r = s * 0.42
  let w = max(1.0, r * 0.12)
  arc(ren, cx, cy, r, 0.0, 2.0 * PI, c, filled = false, width = w)  # face ring
  let eye = max(1.0, r * 0.09)
  drawCircle(ren, cx - r * 0.35, cy - r * 0.30, eye, c)
  drawCircle(ren, cx + r * 0.35, cy - r * 0.30, eye, c)
  arc(ren, cx, cy + r * 0.15, r * 0.55, PI * 0.15, PI * 0.85, c, filled = false, width = w)  # smile

proc drawSymbol(ren: Renderer; id: int; area: Rect; tint: Color) =
  let s = float(min(area.w, area.h))
  let cx = float(area.x) + float(area.w) / 2.0
  let cy = float(area.y) + float(area.h) / 2.0
  case id mod 12
  of 0: drawStar(ren, cx, cy, s, tint)
  of 1: drawHeart(ren, cx, cy, s, tint)
  of 2: drawDiamond(ren, cx, cy, s, tint)
  of 3: drawCircle(ren, cx, cy, s * 0.44, tint)
  of 4: drawTriangle(ren, cx, cy, s, tint)
  of 5: drawSquare(ren, cx, cy, s, tint)
  of 6: drawX(ren, cx, cy, s, tint)
  of 7: drawPlus(ren, cx, cy, s, tint)
  of 8: drawArrowUp(ren, cx, cy, s, tint)
  of 9: drawArrowDown(ren, cx, cy, s, tint)
  of 10: drawBolt(ren, cx, cy, s, tint)
  of 11: drawSmiley(ren, cx, cy, s, tint)
  else: discard

# --- card drawing ------------------------------------------------------------

proc drawCard(ren: Renderer; i: int) =
  let r = cardRects[i]
  let c = cards[i]
  let cx = r.x + r.w div 2

  # horizontal "flip": collapse to the centre line, then grow back
  var w: int
  if c.flip < 0.5:
    w = int(float(r.w) * (1.0 - 2.0 * c.flip))
  else:
    w = int(float(r.w) * (2.0 * c.flip - 1.0))
  if w < 1: w = 1
  let card = Rect(x: cx - w div 2, y: r.y, w: w, h: r.h)

  if w < 9:
    fillRectI(ren, card, if c.flip < 0.5: cCardEdge else: cFaceBorder)
    return

  if c.flip < 0.5:
    # face-down side
    fillBordered(ren, card, cCardEdge, cCardBack, 4)
    if w > 24 and r.h > 24:
      fillRect(ren, float(cx - 4), float(r.y + r.h div 2 - 4), 8.0, 8.0, cCardEdge)
  else:
    # face-up side
    let edge = if c.state == csMatched: cMatch else: cFaceBorder
    fillBordered(ren, card, edge, cFace, 4)
    var pad = (if w < r.h: w else: r.h) div 5
    if pad < 2: pad = 2
    let sym = Rect(x: card.x + pad, y: r.y + pad, w: w - 2 * pad, h: r.h - 2 * pad)
    drawSymbol(ren, c.symbol, sym, symColors[c.symbol mod 12])

# --- screens -----------------------------------------------------------------

proc renderTitle(ren: Renderer) =
  drawTextCentered(ren, "REMEME", 110, 56, cAccent)
  drawTextCentered(ren, "SIZE", 240, 18, cMuted)
  drawCharCentered(ren, '<', titleArrowL, 32, cHudText)
  drawCharCentered(ren, '>', titleArrowR, 32, cHudText)
  drawTextCentered(ren, "4 X " & $rows, float(titleArrowL.y + (titleArrowL.h - 28) div 2), 26, cHudText)
  drawTextCentered(ren, "PAIRS " & $(4 * rows div 2), 390, 20, cMuted)
  drawButton(ren, titleStart, "START", 24)
  drawTextCentered(ren, "ESCAPE QUIT", 700, 16, cMuted)

proc renderPlay(ren: Renderer; now: int) =
  drawText(ren, float(MARGIN), float((HUD_H - 18) div 2), "MOVES " & $moves, cHudText, 18)

  let timeText = "TIME " & formatTime(elapsedS(now))
  let tw = textW(ren, timeText, 18)
  drawText(ren, float(LOGICAL_W - MARGIN - tw), float((HUD_H - 18) div 2), timeText, cHudText, 18)

  hline(ren, HUD_H - 2, cMuted)

  for i in 0 ..< nCards:
    drawCard(ren, i)

proc renderWin(ren: Renderer) =
  drawTextCentered(ren, "YOU WIN", 180, 48, cMatch)
  drawTextCentered(ren, "MOVES " & $moves, 360, 22, cHudText)
  drawTextCentered(ren, "TIME " & formatTime(finalTimeS), 410, 22, cHudText)
  drawButton(ren, winAgain, "AGAIN", 24)
  drawTextCentered(ren, "ESCAPE TITLE", 700, 16, cMuted)

proc frame*(ren: Renderer; now: int) =
  clear(ren, cBg)
  case screen
  of scrTitle: renderTitle(ren)
  of scrPlay: renderPlay(ren, now)
  of scrWin: renderWin(ren)


