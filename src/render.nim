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

proc fillBordered(ren: Renderer; r: Rect; bc, fill: Color; t: float) =
  fillRect(ren, r.x, r.y, r.w, r.h, bc)
  fillRect(ren, r.x + t, r.y + t, max(r.w - 2.0 * t, 1.0), max(r.h - 2.0 * t, 1.0), fill)

proc hline(ren: Renderer; y, w: float; c: Color) =
  fillRect(ren, 0.0, y, w, 2.0, c)

# --- text helpers ------------------------------------------------------------

proc textW(ren: Renderer; text: string; px: float): int =
  textSize(ren, text, px)[0]

proc drawTextCenteredIn(ren: Renderer; r: Rect; text: string; px: float; c: Color) =
  let w = float(textW(ren, text, px))
  drawText(ren, r.x + (r.w - w) / 2.0, r.y + (r.h - px) / 2.0, text, c, px)

proc drawCharCentered(ren: Renderer; ch: char; r: Rect; px: float; c: Color) =
  let s = $ch
  let w = float(textW(ren, s, px))
  drawText(ren, r.x + (r.w - w) / 2.0, r.y + (r.h - px) / 2.0, s, c, px)

proc drawButton(ren: Renderer; r: Rect; label: string; px: float) =
  fillBordered(ren, r, cHudText, cAccent, 3.0)
  let w = float(textW(ren, label, px))
  drawText(ren, r.x + (r.w - w) / 2.0, r.y + (r.h - px) / 2.0, label, cHudText, px)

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
  let r = cardNodes[i].rect
  let c = cards[i]
  let cx = r.x + r.w / 2.0

  # horizontal "flip": collapse to the centre line, then grow back
  var w: float
  if c.flip < 0.5:
    w = r.w * (1.0 - 2.0 * c.flip)
  else:
    w = r.w * (2.0 * c.flip - 1.0)
  if w < 1.0: w = 1.0
  let card = Rect(x: cx - w / 2.0, y: r.y, w: w, h: r.h)

  if w < 9.0:
    fillRect(ren, card.x, card.y, card.w, card.h, if c.flip < 0.5: cCardEdge else: cFaceBorder)
    return

  if c.flip < 0.5:
    # face-down side
    fillBordered(ren, card, cCardEdge, cCardBack, 4.0)
    if w > 24.0 and r.h > 24.0:
      fillRect(ren, cx - 4.0, r.y + r.h / 2.0 - 4.0, 8.0, 8.0, cCardEdge)
  else:
    # face-up side
    let edge = if c.state == csMatched: cMatch else: cFaceBorder
    fillBordered(ren, card, edge, cFace, 4.0)
    var pad = (if w < r.h: w else: r.h) / 5.0
    if pad < 2.0: pad = 2.0
    let sym = Rect(x: card.x + pad, y: r.y + pad, w: card.w - 2.0 * pad, h: r.h - 2.0 * pad)
    drawSymbol(ren, c.symbol, sym, symColors[c.symbol mod 12])

# --- screens -----------------------------------------------------------------

proc renderTitle(ren: Renderer) =
  drawTextCenteredIn(ren, titleLabelNode.rect, "REMEME", scl(56), cAccent)
  drawTextCenteredIn(ren, sizeLabelNode.rect, "SIZE", scl(18), cMuted)
  drawCharCentered(ren, '<', titleArrowL.rect, scl(32), cHudText)
  drawTextCenteredIn(ren, sizeTextNode.rect, "4 X " & $rows, scl(26), cHudText)
  drawCharCentered(ren, '>', titleArrowR.rect, scl(32), cHudText)
  drawTextCenteredIn(ren, pairsLabelNode.rect, "PAIRS " & $(COLS * rows div 2), scl(20), cMuted)
  drawButton(ren, titleStart.rect, "START", scl(24))
  drawTextCenteredIn(ren, titleFooterNode.rect, "ESCAPE QUIT", scl(16), cMuted)

proc renderPlay(ren: Renderer; now: int) =
  let hud = hudNode.rect
  let fs = scl(18.0)
  let timeText = "TIME " & formatTime(elapsedS(now))

  if landscape:
    # side panel: MOVES above TIME, plus a vertical divider.
    drawText(ren, hud.x + scl(12.0), hud.y + scl(16.0), "MOVES " & $moves, cHudText, fs)
    drawText(ren, hud.x + scl(12.0), hud.y + scl(16.0) + fs + scl(8.0), timeText, cHudText, fs)
    fillRect(ren, hud.x + hud.w, hud.y, 2.0, hud.h, cMuted)
  else:
    drawText(ren, hud.x, hud.y + (hud.h - fs) / 2.0, "MOVES " & $moves, cHudText, fs)
    let tw = float(textW(ren, timeText, fs))
    drawText(ren, hud.x + hud.w - tw, hud.y + (hud.h - fs) / 2.0, timeText, cHudText, fs)
    hline(ren, hud.y + hud.h - 2.0, playRoot.rect.w, cMuted)

  for i in 0 ..< nCards:
    drawCard(ren, i)

proc renderWin(ren: Renderer) =
  drawTextCenteredIn(ren, winTitleNode.rect, "YOU WIN", scl(48), cMatch)
  drawTextCenteredIn(ren, winMovesNode.rect, "MOVES " & $moves, scl(22), cHudText)
  drawTextCenteredIn(ren, winTimeNode.rect, "TIME " & formatTime(finalTimeS), scl(22), cHudText)
  drawButton(ren, winAgain.rect, "AGAIN", scl(24))
  drawTextCenteredIn(ren, winFooterNode.rect, "ESCAPE TITLE", scl(16), cMuted)

proc frame*(ren: Renderer; now: int) =
  clear(ren, cBg)
  case screen
  of scrTitle: renderTitle(ren)
  of scrPlay: renderPlay(ren, now)
  of scrWin: renderWin(ren)


