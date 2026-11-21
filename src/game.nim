# game.nim — rememe game state + logic (pure Nim, no gfx dependency).
#
# Port of rememe's src/rememe.c to Nim. Everything here is plain Nim so the
# logic is easy to reason about in isolation; drawing lives in render.nim and
# the main loop + input in rememe.nim.

type
  CardState* = enum
    csHidden, csRevealed, csMatched

  Screen* = enum
    scrTitle, scrPlay, scrWin

  Card* = object
    symbol*: int      # which icon this card shows (0 .. pairs-1)
    state*: CardState # csHidden / csRevealed / csMatched
    flip*: float      # 0 = face-down, 1 = face-up (animation progress)

  Rect* = object
    x*, y*, w*, h*: int

# --- constants --------------------------------------------------------------

const
  LOGICAL_W* = 480
  LOGICAL_H* = 800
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
  cardRects*: array[MAX_CARDS, Rect]
  rows* = DEFAULT_ROWS
  nCards* = 0
  screen* = scrTitle
  moves* = 0
  finalTimeS* = 0

  # fixed UI rectangles (positions chosen for the 480x800 canvas)
  titleArrowL* = Rect(x: 100, y: 280, w: 64, h: 64)
  titleArrowR* = Rect(x: 340, y: 280, w: 64, h: 64)
  titleStart* = Rect(x: 140, y: 470, w: 200, h: 64)
  winAgain* = Rect(x: 140, y: 520, w: 200, h: 64)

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

proc pointInRect(x, y: int; r: Rect): bool =
  x >= r.x and x < r.x + r.w and y >= r.y and y < r.y + r.h

proc layoutCards() =
  let areaX = MARGIN
  let areaY = HUD_H + MARGIN
  let areaW = LOGICAL_W - 2 * MARGIN
  let areaH = LOGICAL_H - areaY - MARGIN
  let cw = (areaW - (COLS - 1) * GAP) div COLS
  let ch = (areaH - (rows - 1) * GAP) div rows

  var i = 0
  for r in 0 ..< rows:
    for c in 0 ..< COLS:
      cardRects[i] = Rect(x: areaX + c * (cw + GAP),
                          y: areaY + r * (ch + GAP),
                          w: cw, h: ch)
      inc i

proc initBoard(now: int) =
  nCards = COLS * rows
  rngState = uint32(now) xor 0x9E3779B9'u32

  for i in 0 ..< nCards:
    cards[i] = Card(symbol: i div 2, state: csHidden, flip: 0.0)

  # Fisher-Yates shuffle
  for i in countdown(nCards - 1, 1):
    let j = int(rngNext() mod uint32(i + 1))
    swap(cards[i].symbol, cards[j].symbol)

  layoutCards()
  first = -1
  second = -1
  moves = 0
  mismatchTimer = 0
  playStartTicks = now
  finalTimeS = 0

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

proc handleTap*(x, y, now: int) =
  case screen
  of scrTitle:
    if pointInRect(x, y, titleArrowL):
      if rows > MIN_ROWS: dec rows
    elif pointInRect(x, y, titleArrowR):
      if rows < MAX_ROWS: inc rows
    elif pointInRect(x, y, titleStart):
      startGame(now)
  of scrPlay:
    for i in 0 ..< nCards:
      if pointInRect(x, y, cardRects[i]):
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
    if pointInRect(x, y, winAgain):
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
