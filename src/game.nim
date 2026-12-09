# game.nim — rememe game state + logic (pure Nim; no gfx dependency).
#
# Uses ui/layout (pure geometry) for responsive layout: the layout tree is
# built here and re-flowed on resize, so drawing (render.nim) and hit-testing
# read node rects instead of fixed constants. Drawing lives in render.nim and
# the main loop + input in rememe.nim.

import ui/layout
export layout    # re-export Rect, Node, Hints, applyLayout for render.nim

import ui/events    # hitRect for input hit-testing
import std/math     # sqrt for adaptive grid columns

type
  CardState* = enum
    csHidden, csRevealed, csMatched

  Screen* = enum
    scrTitle, scrPlay, scrWin

  Card* = object
    symbol*: int      # which icon this card shows (0 .. pairs-1)
    state*: CardState # csHidden / csRevealed / csMatched
    flip*: float      # 0 = face-down, 1 = face-up (animation progress)

# --- constants --------------------------------------------------------------

const
  DESKTOP_WIN_W* = 360
  DESKTOP_WIN_H* = 600

  COLS* = 4
  MIN_ROWS* = 3
  MAX_ROWS* = 6
  DEFAULT_ROWS* = 4

  MAX_CARDS* = COLS * MAX_ROWS     # 24
  MAX_PAIRS* = MAX_CARDS div 2     # 12

  MARGIN* = 12
  GAP* = 10
  HUD_H* = 80

  FLIP_SPEED* = 7.0  # card flip animation, full flips per second
  PAUSE_MS* = 900    # how long a mismatched pair stays revealed

# --- game state (read by render.nim; mutated here and in rememe.nim) --------

var
  cards*: array[MAX_CARDS, Card]
  rows* = DEFAULT_ROWS
  nCards* = 0
  screen* = scrTitle
  moves* = 0
  finalTimeS* = 0

  # layout tree (re-flowed on resize)
  titleRoot*, playRoot*, winRoot*: Node
  hudNode*, gridNode*: Node
  titleArrowL*, titleArrowR*, titleStart*, winAgain*: Node
  titleLabelNode*, sizeLabelNode*, sizeTextNode*, pairsLabelNode*, titleFooterNode*: Node
  winTitleNode*, winMovesNode*, winTimeNode*, winFooterNode*: Node
  cardNodes*: seq[Node]
  lastW*, lastH*: float
  uiScale* = 1.0              # responsive UI scale (1.0 at phone size)
  landscape* = false          # true when the window is wider than tall

# private state
var
  first = -1
  second = -1
  mismatchTimer = 0
  playStartTicks = 0
  rngState = 0'u32

# --- tiny deterministic PRNG (xorshift32) ------------------------------------

proc rngNext(): uint32 =
  var x = rngState
  x = x xor (x shl 13)
  x = x xor (x shr 17)
  x = x xor (x shl 5)
  rngState = x
  x

# --- setup & helper logic ----------------------------------------------------

proc scl*(v: float): float = v * uiScale

proc buildLayout*() =
  ## Build the three screen layouts once; re-flow them with relayout().

  # ---- title screen (content vertically centered, footer bottom-docked) ----
  titleRoot = Node(kind: lkVertical, hints: {hFillX, hFillY},
                   padL: float(MARGIN), padR: float(MARGIN), padT: scl(20.0), padB: scl(20.0), gapV: 10.0)
  titleFooterNode = Node(kind: lkLeaf, hints: {hFillX, hSideBottom}, minH: scl(34.0))
  let titleCenter = Node(kind: lkMatrix, hints: {hFillX, hFillY}, cols: 1)
  let titleContent = Node(kind: lkVertical, hints: {hFillX, hCenterY, hFillCol, hFillRow}, gapV: 10.0)
  titleLabelNode = Node(kind: lkLeaf, hints: {hFillX}, minH: scl(96.0))
  sizeLabelNode = Node(kind: lkLeaf, hints: {hFillX}, minH: scl(34.0))
  let sizeRow = Node(kind: lkHorizontal, hints: {hCenterX}, gapH: 8.0, minH: scl(64.0))
  titleArrowL = Node(kind: lkLeaf, hints: {hFixW, hFixH}, fixedW: scl(64.0), fixedH: scl(64.0))
  sizeTextNode = Node(kind: lkLeaf, hints: {hFixW, hFixH}, fixedW: scl(120.0), fixedH: scl(64.0))
  titleArrowR = Node(kind: lkLeaf, hints: {hFixW, hFixH}, fixedW: scl(64.0), fixedH: scl(64.0))
  sizeRow.children = @[titleArrowL, sizeTextNode, titleArrowR]
  pairsLabelNode = Node(kind: lkLeaf, hints: {hFillX}, minH: scl(34.0))
  titleStart = Node(kind: lkLeaf, hints: {hCenterX, hFixW, hFixH}, fixedW: scl(200.0), fixedH: scl(64.0))
  titleContent.children = @[titleLabelNode, sizeLabelNode, sizeRow, pairsLabelNode, titleStart]
  titleCenter.children = @[titleContent]
  titleRoot.children = @[titleFooterNode, titleCenter]

  # ---- play screen (HUD top; board constrained + centered) ----
  playRoot = Node(kind: lkVertical, hints: {hFillX, hFillY},
                  padL: float(MARGIN), padR: float(MARGIN), padT: 0.0, padB: float(MARGIN))
  hudNode = Node(kind: lkLeaf, hints: {hFillX}, minH: scl(float(HUD_H)))
  gridNode = Node(kind: lkMatrix, hints: {hFillX, hFillY, hCenterX}, cols: COLS,
                  gapH: float(GAP), gapV: float(GAP))
  playRoot.children = @[hudNode, gridNode]

  # ---- win screen (content vertically centered, footer bottom-docked) ----
  winRoot = Node(kind: lkVertical, hints: {hFillX, hFillY},
                 padL: float(MARGIN), padR: float(MARGIN), padT: scl(20.0), padB: scl(20.0), gapV: 12.0)
  winFooterNode = Node(kind: lkLeaf, hints: {hFillX, hSideBottom}, minH: scl(34.0))
  let winCenter = Node(kind: lkMatrix, hints: {hFillX, hFillY}, cols: 1)
  let winContent = Node(kind: lkVertical, hints: {hFillX, hCenterY, hFillCol, hFillRow}, gapV: 12.0)
  winTitleNode = Node(kind: lkLeaf, hints: {hFillX}, minH: scl(96.0))
  winMovesNode = Node(kind: lkLeaf, hints: {hFillX}, minH: scl(40.0))
  winTimeNode = Node(kind: lkLeaf, hints: {hFillX}, minH: scl(40.0))
  winAgain = Node(kind: lkLeaf, hints: {hCenterX, hFixW, hFixH}, fixedW: scl(200.0), fixedH: scl(64.0))
  winContent.children = @[winTitleNode, winMovesNode, winTimeNode, winAgain]
  winCenter.children = @[winContent]
  winRoot.children = @[winFooterNode, winCenter]

proc rebuildGrid() =
  nCards = COLS * rows
  gridNode.children.setLen(0)
  cardNodes = newSeq[Node](nCards)
  for i in 0 ..< nCards:
    let card = Node(kind: lkLeaf, hints: {hFillX, hFillY, hFillCol, hFillRow})
    gridNode.children.add(card)
    cardNodes[i] = card

proc nearestDivisor(n, target: int): int =
  ## Divisor of `n` closest to `target` (avoids empty cells in the grid).
  var best = 1
  var bestDiff = n
  var d = 1
  while d * d <= n:
    if n mod d == 0:
      let hi = n div d
      if abs(d - target) < bestDiff: bestDiff = abs(d - target); best = d
      if abs(hi - target) < bestDiff: bestDiff = abs(hi - target); best = hi
    inc d
  best

proc relayout*(w, h: float) =
  lastW = w; lastH = h
  landscape = w > h

  # responsive UI scale: shrink on small windows, enlarge on big ones.
  var s = min(w / 480.0, h / 800.0)
  if s < 0.55: s = 0.55
  if s > 1.5: s = 1.5
  if abs(s - uiScale) > 0.01:
    uiScale = s
    buildLayout()
    rebuildGrid()

  # choose grid columns: fixed in portrait, adapted to the screen in landscape
  # (square-ish cards) — the divisor of nCards nearest the ideal column count.
  if nCards > 0:
    if landscape:
      let regionW = w - 2.0 * float(MARGIN) - scl(150.0)
      let boardH = h - float(MARGIN)
      if regionW > 1.0 and boardH > 1.0:
        let ideal = int(sqrt(float(nCards) * regionW / boardH) + 0.5)
        gridNode.cols = max(2, nearestDivisor(nCards, max(2, ideal)))
    else:
      gridNode.cols = COLS
  else:
    gridNode.cols = COLS

  # configure the play screen per orientation.
  if landscape:
    # side-by-side: HUD panel left, board right.
    playRoot.kind = lkHorizontal
    hudNode.hints = {hFillY}
    hudNode.minW = scl(150.0)
    hudNode.minH = 0.0
    hudNode.maxW = 0.0
    gridNode.hints = {hFillX, hFillY, hCenterX}
    playRoot.children = @[hudNode, gridNode]
  else:
    # portrait: HUD strip top, board below.
    playRoot.kind = lkVertical
    hudNode.hints = {hFillX}
    hudNode.minH = scl(float(HUD_H))
    hudNode.minW = 0.0
    hudNode.maxW = 0.0
    gridNode.hints = {hFillX, hFillY, hCenterX}
    playRoot.children = @[hudNode, gridNode]

  applyLayout(titleRoot, Rect(x: 0.0, y: 0.0, w: w, h: h))
  applyLayout(playRoot, Rect(x: 0.0, y: 0.0, w: w, h: h))
  applyLayout(winRoot, Rect(x: 0.0, y: 0.0, w: w, h: h))

proc changeRows*(delta: int) =
  let nr = rows + delta
  if nr < MIN_ROWS or nr > MAX_ROWS: return
  rows = nr
  rebuildGrid()
  if lastW > 0.0 and lastH > 0.0:
    relayout(lastW, lastH)

proc initBoard(now: int) =
  nCards = COLS * rows
  rngState = uint32(now) xor 0x9E3779B9'u32

  for i in 0 ..< nCards:
    cards[i] = Card(symbol: i div 2, state: csHidden, flip: 0.0)

  # Fisher-Yates shuffle
  for i in countdown(nCards - 1, 1):
    let j = int(rngNext() mod uint32(i + 1))
    swap(cards[i].symbol, cards[j].symbol)

  rebuildGrid()
  first = -1
  second = -1
  moves = 0
  mismatchTimer = 0
  playStartTicks = now
  finalTimeS = 0
  if lastW > 0.0 and lastH > 0.0:
    relayout(lastW, lastH)

proc startGame*(now: int) =
  initBoard(now)
  screen = scrPlay

proc allMatched(): bool =
  for i in 0 ..< nCards:
    if cards[i].state != csMatched:
      return false
  true

proc elapsedS*(now: int): int =
  (now - playStartTicks) div 1000

proc pad2(n: int): string =
  if n < 10: "0" & $n else: $n

proc formatTime*(secs: int): string =
  var s = secs
  if s < 0: s = 0
  pad2(s div 60) & ":" & pad2(s mod 60)

# --- input -------------------------------------------------------------------

proc resolveMismatch() =
  if first >= 0: cards[first].state = csHidden
  if second >= 0: cards[second].state = csHidden
  first = -1
  second = -1
  mismatchTimer = 0

proc handleTap*(x, y: float; now: int) =
  case screen
  of scrTitle:
    if hitRect(x, y, titleArrowL.rect.x, titleArrowL.rect.y, titleArrowL.rect.w, titleArrowL.rect.h):
      changeRows(-1)
    elif hitRect(x, y, titleArrowR.rect.x, titleArrowR.rect.y, titleArrowR.rect.w, titleArrowR.rect.h):
      changeRows(1)
    elif hitRect(x, y, sizeTextNode.rect.x, sizeTextNode.rect.y, sizeTextNode.rect.w, sizeTextNode.rect.h):
      changeRows(1)
    elif hitRect(x, y, titleStart.rect.x, titleStart.rect.y, titleStart.rect.w, titleStart.rect.h):
      startGame(now)
  of scrPlay:
    for i in 0 ..< nCards:
      let r = cardNodes[i].rect
      if hitRect(x, y, r.x, r.y, r.w, r.h):
        let c = addr cards[i]
        if c.state != csHidden:
          return  # already revealed or matched: ignore
        if mismatchTimer > 0:
          resolveMismatch()
        c.state = csRevealed
        if first < 0:
          first = i
        elif second < 0:
          second = i
          inc moves
          if cards[first].symbol == cards[second].symbol:
            cards[first].state = csMatched
            cards[second].state = csMatched
            first = -1
            second = -1
            if allMatched():
              finalTimeS = elapsedS(now)
              screen = scrWin
          else:
            mismatchTimer = PAUSE_MS
        return
  of scrWin:
    if hitRect(x, y, winAgain.rect.x, winAgain.rect.y, winAgain.rect.w, winAgain.rect.h):
      startGame(now)

# --- update (animation / timers) ---------------------------------------------

proc update*(dt: float) =
  for i in 0 ..< nCards:
    let target = if cards[i].state == csHidden: 0.0 else: 1.0
    let step = FLIP_SPEED * dt
    if cards[i].flip < target:
      cards[i].flip += step
      if cards[i].flip > target: cards[i].flip = target
    elif cards[i].flip > target:
      cards[i].flip -= step
      if cards[i].flip < target: cards[i].flip = target

  if screen == scrPlay and mismatchTimer > 0:
    mismatchTimer -= int(dt * 1000.0)
    if mismatchTimer <= 0:
      resolveMismatch()
