## globmatch: a glob pattern matcher written in plain Nim.
##
## No C library, no regular expressions, no recursion over the pattern: a
## pattern is compiled into tokens and matched with a table over the input,
## so the time is O(tokens * input length) for a pattern without ``@(...)``-style
## groups. A pattern such as ``a*a*a*a*a*b`` cannot make the matcher run for ever.
## A group runs its own tokens once for each start, and a match keeps what a
## group found for a start (up to `memoBudget`), so the nesting of groups does not
## multiply the time; the depth is limited by `maxExtDepth`. The time of a
## pattern with groups is about the number of groups times the input length
## squared (measured: ``*(*(*(a)))c`` takes 0.04 s on 400 bytes, 0.27 s on 800).
##
## Syntax:
##
## =============  =========================================================
## ``?``          one character (a whole UTF-8 sequence), never ``/``
## ``*``          zero or more characters, never ``/``
## ``**/``        zero or more directories (only as a whole path segment)
## ``/**``        the directory and everything below (only as a whole last
##                path segment): ``src/**`` matches ``src``, ``src/`` and ``src/a/b``
## ``[abc]``      one character of the set; ranges ``[a-z]``
## ``[!abc]``     one character not in the set (``[^abc]`` is the same)
## ``[[:digit:]]``  a POSIX class: alpha digit alnum upper lower space
##                punct xdigit
## ``{a,b}``      alternatives; they may be nested: ``{a,b{c,d}}``
## ``{1..3}``     a range of integers: ``{3..1}``, ``{01..10}``, ``{1..10..3}``
## ``@(a|b)``     exactly one of the alternatives
## ``?(a|b)``     none or one of them
## ``*(a|b)``     any number of them
## ``+(a|b)``     one or more of them
## ``!(a|b)``     anything within a segment that is none of them
## ``!pattern``   in a list (`globMatchList`): an exclusion
## ``\x``         the character ``x`` itself
## =============  =========================================================
##
## Rules that follow the shell and ``.gitignore`` use:
##
## * ``?``, ``*`` and a class never match ``/``, and they do not match a dot
##   at the start of a path segment unless ``goMatchDot`` is set. A dot written
##   in the pattern always matches.
## * ``**`` that is not a whole path segment (``a**b``, ``**x``, ``x**``) matches any
##   characters, ``/`` included (it still does not match a leading dot).
## * An unterminated ``[`` or ``{`` and a ``{...}`` without a comma are plain
##   characters.
## * Matching is on the whole string, not on a part of it.

import std/[unicode, strutils, tables, sets]

type
  GlobOption* = enum
    ## One setting of a match; `GlobOptions` is a set of them.
    goMatchDot ## wildcards also match a dot at the start of a segment
    goIgnoreCase ## compare letters without regard to case (Unicode simple case)
    goNoBraces ## ``{a,b}`` is not special
    goNoGlobstar ## ``**`` is the same as ``*``
    goNoExtglob ## ``@(a|b)``, ``!(a)``, ``?(a)``, ``*(a)``, ``+(a)`` are not special

  GlobOptions* = set[GlobOption]
    ## The settings of a match; the default `{}` is the plain shell-style rules.

  GlobError* = object of ValueError
    ## A pattern that cannot be compiled: an empty range such as ``[z-a]``,
    ## an unknown ``[:name:]`` class, or more than `maxAlternatives` results
    ## of ``{a,b}``.

  TokKind = enum
    tkLit
    tkAny
    tkClass
    tkStar
    tkDeepStar
    tkGlobDirs
    tkGlobRest
    tkGlobTail
    tkExt

  ClassItem = tuple[lo, hi: int]

  Token = object
    case kind: TokKind
    of tkLit:
      ch: int
    of tkClass:
      items: seq[ClassItem]
      negate: bool
    of tkExt:
      mode: char ## one of @ ! ? * +
      id: int ## the number of the group in its pattern
      alts: seq[seq[Token]]
      plain: bool ## every alternative is characters only (literals, ``?``, classes)
    else:
      discard

  Glob* = object
    ## A compiled pattern. Compile once with `compileGlob`, match many times.
    alts: seq[seq[Token]]
    opts: GlobOptions

  GlobSet* = object
    ## Include and exclude patterns compiled by `compileGlobSet`. A string matches
    ## when it matches an include (any string, when there is none) and no exclude.
    includes: seq[Glob]
    excludes: seq[Glob]

const
  maxAlternatives* = 1024
    ## The largest number of patterns that ``{a,b}`` and ``{1..9}`` may expand to.
  maxExtDepth* = 3 ## The deepest nesting of ``@(...)``-style groups.
  memoBudget = 64 * 1024 * 1024
    ## The most bytes that one match keeps of the results of its groups.

# ---------------------------------------------------------------- UTF-8

proc decode(s: string, i: int): tuple[r, w: int] {.inline.} =
  ## The character at byte `i` and its length in bytes. A byte that does not
  ## start a well-formed UTF-8 sequence (a stray continuation byte, an
  ## overlong form, a sequence cut by the end of the string) is one character
  ## of its own, outside the Unicode range, so it matches only itself, a `?`
  ## or a `*`; the length never goes past the end of the string.
  let b = ord(s[i])
  template cont(k: int): bool =
    ## True when byte `i + k` exists and is a continuation byte (10xxxxxx).
    i + k < s.len and (ord(s[i + k]) and 0xC0) == 0x80

  template low(k: int): int =
    ## The six payload bits of the continuation byte `i + k`.
    ord(s[i + k]) and 0x3F

  if b < 0x80:
    return (b, 1)
  if b >= 0xC2 and b <= 0xDF and cont(1):
    return (((b and 0x1F) shl 6) or low(1), 2)
  if b >= 0xE0 and b <= 0xEF and cont(1) and cont(2):
    let r = ((b and 0x0F) shl 12) or (low(1) shl 6) or low(2)
    if r >= 0x800 and (r < 0xD800 or r > 0xDFFF):
      return (r, 3)
  if b >= 0xF0 and b <= 0xF4 and cont(1) and cont(2) and cont(3):
    let r = ((b and 0x07) shl 18) or (low(1) shl 12) or (low(2) shl 6) or low(3)
    if r >= 0x10000 and r <= 0x10FFFF:
      return (r, 4)
  (0x110000 + b, 1)

# ---------------------------------------------------------------- brace expansion

proc classEnd(p: string, start: int): int =
  ## Index of the ``]`` that closes the class opened at `start`, or -1.
  var j = start + 1
  if j < p.len and p[j] in {'!', '^'}:
    inc j
  if j < p.len and p[j] == ']':
    inc j
  while j < p.len:
    case p[j]
    of '\\':
      j += 2
      continue
    of '[':
      if j + 1 < p.len and p[j + 1] == ':':
        let e = p.find(":]", j + 2)
        if e >= 0:
          j = e + 2
          continue
    of ']':
      return j
    else:
      discard
    inc j
  -1

proc numericRange(inner: string): seq[string] =
  ## The numbers of ``{1..3}``, ``{3..1}``, ``{01..10}`` or ``{1..10..2}``
  ## (`inner` is the text between the braces), or nothing when `inner` is not
  ## such a range. A leading zero in either end pads every number to the same
  ## width. Raises `GlobError` when the range is longer than `maxAlternatives`.
  let parts = inner.split("..")
  if parts.len notin {2, 3}:
    return
  var nums: seq[int]
  var width = 0
  var padded = false
  for k, part in parts:
    var d = part
    if d.len > 0 and d[0] == '-':
      d = d[1 .. ^1]
    if d.len == 0 or d.len > 9 or not d.allCharsInSet(Digits):
      return
    if k < 2:
      width = max(width, part.len)
      if d.len > 1 and d[0] == '0':
        padded = true
    nums.add parseInt(part)
  let step =
    if nums.len == 3:
      abs(nums[2])
    else:
      1
  if step == 0:
    return
  let count = abs(nums[1] - nums[0]) div step + 1
  if count > maxAlternatives:
    raise newException(
      GlobError, "the range expands to more than " & $maxAlternatives & " alternatives"
    )
  var v = nums[0]
  for _ in 0 ..< count:
    var text = $abs(v)
    if padded:
      text = text.align(width - (if v < 0: 1 else: 0), '0')
    result.add (if v < 0: "-" & text else: text)
    v += (if nums[1] >= nums[0]: step else: -step)

proc expandBraces(p: string, count: var int): seq[string] =
  ## Expand every top-level ``{a,b}`` of `p`, nested ones too; `count` is the
  ## number of results so far, and `maxAlternatives` is the limit.
  var i = 0
  while i < p.len:
    case p[i]
    of '\\':
      i += 2
    of '[':
      let e = classEnd(p, i)
      i =
        if e < 0:
          i + 1
        else:
          e + 1
    of '{':
      var depth = 1
      var j = i + 1
      var commas: seq[int]
      while j < p.len:
        case p[j]
        of '\\':
          j += 2
          continue
        of '[':
          let e = classEnd(p, j)
          if e >= 0:
            j = e + 1
            continue
        of '{':
          inc depth
        of '}':
          dec depth
          if depth == 0:
            break
        of ',':
          if depth == 1:
            commas.add j
        else:
          discard
        inc j
      var numbers: seq[string]
      if j < p.len and depth == 0 and commas.len == 0:
        numbers = numericRange(p[i + 1 ..< j])
      if numbers.len > 0:
        let prefix = p[0 ..< i]
        let suffix = p[j + 1 .. ^1]
        for num in numbers:
          result.add expandBraces(prefix & num & suffix, count)
        return
      if j < p.len and depth == 0 and commas.len > 0:
        let prefix = p[0 ..< i]
        let suffix = p[j + 1 .. ^1]
        var bounds = @[i + 1]
        for c in commas:
          bounds.add c + 1
        var ends = commas
        ends.add j
        for k in 0 ..< bounds.len:
          let part = p[bounds[k] ..< ends[k]]
          result.add expandBraces(prefix & part & suffix, count)
        return
      inc i
    else:
      inc i
  inc count
  if count > maxAlternatives:
    raise newException(
      GlobError,
      "the pattern expands to more than " & $maxAlternatives & " alternatives",
    )
  result = @[p]

# ---------------------------------------------------------------- compiling

proc addPosixClass(items: var seq[ClassItem], name: string) =
  ## Add the ranges of the POSIX class `name` (ASCII only) to `items`.
  case name
  of "alpha":
    items.add (int('a'), int('z'))
    items.add (int('A'), int('Z'))
  of "digit":
    items.add (int('0'), int('9'))
  of "alnum":
    items.add (int('a'), int('z'))
    items.add (int('A'), int('Z'))
    items.add (int('0'), int('9'))
  of "upper":
    items.add (int('A'), int('Z'))
  of "lower":
    items.add (int('a'), int('z'))
  of "space":
    items.add (9, 13)
    items.add (32, 32)
  of "punct":
    items.add (33, 47)
    items.add (58, 64)
    items.add (91, 96)
    items.add (123, 126)
  of "xdigit":
    items.add (int('0'), int('9'))
    items.add (int('a'), int('f'))
    items.add (int('A'), int('F'))
  else:
    raise newException(GlobError, "unknown character class [:" & name & ":]")

proc parseClass(p: string, start, e: int): Token =
  ## `start` is the ``[``, `e` the closing ``]``.
  result = Token(kind: tkClass)
  var i = start + 1
  if p[i] in {'!', '^'}:
    result.negate = true
    inc i
  var first = true
  while i < e:
    # A POSIX class, such as [:digit:].
    if p[i] == '[' and i + 1 < e and p[i + 1] == ':':
      let q = p.find(":]", i + 2)
      if q >= 0 and q < e + 0:
        addPosixClass(result.items, p[i + 2 ..< q])
        i = q + 2
        first = false
        continue
    if p[i] == '\\' and i + 1 < e:
      inc i
    let (lo, lw) = decode(p, i)
    i += lw
    first = false
    if i + 1 < e and p[i] == '-':
      inc i
      if p[i] == '\\' and i + 1 < e:
        inc i
      let (hi, hw) = decode(p, i)
      i += hw
      if hi < lo:
        raise newException(GlobError, "empty range in a character class")
      result.items.add (lo, hi)
    else:
      result.items.add (lo, lo)
  discard first

proc fold(c: int, opts: GlobOptions): int =
  ## The character `c` as it is compared: in lower case with `goIgnoreCase`.
  if goIgnoreCase in opts:
    int(toLower(Rune(c)))
  else:
    c

proc extClose(p: string, open: int, bars: var seq[int]): int =
  ## The index of the ``)`` that closes the ``(`` at `open`, or -1. `bars`
  ## gets the indexes of the ``|`` of the top level.
  var depth = 1
  var j = open + 1
  while j < p.len:
    case p[j]
    of '\\':
      j += 2
      continue
    of '[':
      let e = classEnd(p, j)
      if e >= 0:
        j = e + 1
        continue
    of '(':
      inc depth
    of ')':
      dec depth
      if depth == 0:
        return j
    of '|':
      if depth == 1:
        bars.add j
    else:
      discard
    inc j
  -1

proc tokenizeIn(p: string, opts: GlobOptions, depth: int, ids: var int): seq[Token] =
  ## Turn one pattern, with no braces left, into tokens. `ids` numbers the
  ## groups of the pattern.
  var i = 0
  while i < p.len:
    if goNoExtglob notin opts and p[i] in {'@', '!', '?', '*', '+'} and i + 1 < p.len and
        p[i + 1] == '(':
      var bars: seq[int]
      let c = extClose(p, i + 1, bars)
      if c >= 0:
        if depth >= maxExtDepth:
          raise newException(
            GlobError,
            "groups such as @(...) are nested more than " & $maxExtDepth & " deep",
          )
        var tok = Token(kind: tkExt, mode: p[i], id: ids)
        inc ids
        var b = i + 2
        bars.add c
        for e in bars:
          tok.alts.add tokenizeIn(p[b ..< e], opts, depth + 1, ids)
          b = e + 1
        tok.plain = true
        for alt in tok.alts:
          for x in alt:
            if x.kind notin {tkLit, tkAny, tkClass}:
              tok.plain = false
        result.add tok
        i = c + 1
        continue
    case p[i]
    of '\\':
      if i + 1 < p.len:
        inc i
      let (r, w) = decode(p, i)
      result.add Token(kind: tkLit, ch: fold(r, opts))
      i += w
    of '?':
      result.add Token(kind: tkAny)
      inc i
    of '*':
      let segStart =
        result.len == 0 or (result[^1].kind == tkLit and result[^1].ch == int('/'))
      var n = 0
      while i < p.len and p[i] == '*':
        inc n
        inc i
      if n >= 2 and segStart and goNoGlobstar notin opts:
        if i == p.len:
          if result.len >= 2:
            # "dir/**" also matches "dir" itself: drop the slash
            result.setLen(result.len - 1)
            result.add Token(kind: tkGlobTail)
          else:
            result.add Token(kind: tkGlobRest)
          continue
        elif p[i] == '/':
          inc i
          result.add Token(kind: tkGlobDirs)
          continue
      if n >= 2 and goNoGlobstar notin opts:
        result.add Token(kind: tkDeepStar) # ** inside a segment: crosses /
      else:
        result.add Token(kind: tkStar)
    of '[':
      let e = classEnd(p, i)
      if e < 0:
        result.add Token(kind: tkLit, ch: int('['))
        inc i
      else:
        result.add parseClass(p, i, e)
        i = e + 1
    else:
      let (r, w) = decode(p, i)
      result.add Token(kind: tkLit, ch: fold(r, opts))
      i += w

proc tokenize(p: string, opts: GlobOptions): seq[Token] =
  ## Tokens of one pattern with no braces left.
  var ids = 0
  tokenizeIn(p, opts, 0, ids)

proc compileGlob*(pattern: string, opts: GlobOptions = {}): Glob =
  ## Compile `pattern`. Raises `GlobError` for a pattern that cannot be used.
  result.opts = opts
  var patterns: seq[string]
  if goNoBraces in opts:
    patterns = @[pattern]
  else:
    var count = 0
    patterns = expandBraces(pattern, count)
  # {a,,,b} gives the same pattern more than once; a match is true when any
  # of them matches, so each pattern is kept once.
  var seen = initHashSet[string]()
  for p in patterns:
    if not seen.containsOrIncl(p):
      result.alts.add tokenize(p, opts)

# ---------------------------------------------------------------- matching

proc leadingDot(s: string, k: int): bool {.inline.} =
  ## True when the byte `k` of `s` is a dot at the start of a path segment.
  s[k] == '.' and (k == 0 or s[k - 1] == '/')

proc classHas(t: Token, r: Rune, ignoreCase: bool): bool =
  ## True when the character `r` is accepted by the class token `t`.
  var hit = false
  for it in t.items:
    let c = int(r)
    if (c >= it.lo and c <= it.hi) or (
      ignoreCase and (
        (int(toLower(r)) >= it.lo and int(toLower(r)) <= it.hi) or
        (int(toUpper(r)) >= it.lo and int(toUpper(r)) <= it.hi)
      )
    ):
      hit = true
      break
  hit != t.negate

proc charOk(t: Token, s: string, opts: GlobOptions, i: int, rc: int): bool =
  ## True when the character `rc` at byte `i` is accepted by the literal, ``?``
  ## or class token `t`.
  let r = Rune(rc)
  case t.kind
  of tkLit:
    (if goIgnoreCase in opts: int(toLower(r)) else: int(r)) == t.ch
  of tkAny:
    s[i] != '/' and (goMatchDot in opts or not leadingDot(s, i))
  else:
    s[i] != '/' and (goMatchDot in opts or not leadingDot(s, i)) and
      classHas(t, r, goIgnoreCase in opts)

type Memo = object
  ## What one match has worked out about its groups: the end positions of
  ## the group with the number `id` for a start `i` are in `ends[id, i]`.
  ## A group depends on its start only, so it is worked out once, however
  ## many times an outer group asks. Past `memoBudget` bytes nothing more is
  ## kept (the answers are then worked out again, as slowly as before).
  ends: Table[(int, int), seq[bool]]
  bytes: int

proc runTokens(
  toks: seq[Token], s: string, opts: GlobOptions, init: seq[bool], memo: var Memo
): seq[bool]
  ## Forward declaration, see below: the end positions of `toks` that start
  ## at the positions marked in `init`.

proc markedRange(row: seq[bool], a, b: int): (int, int) =
  ## The first and the last marked position of `row` between `a` and `b`;
  ## (-1, -1) when there is none.
  var first = -1
  var last = -1
  for k in a .. b:
    if row[k]:
      if first < 0:
        first = k
      last = k
  (first, last)

proc altStarts(alt: seq[Token], s: string, opts: GlobOptions, i: int): bool =
  ## False when the alternative `alt` cannot have an end for the start `i`
  ## because its first token is a character (a literal, ``?`` or a class)
  ## that is not at `i`; true otherwise. It costs no row of the length of `s`.
  if alt.len == 0 or alt[0].kind notin {tkLit, tkAny, tkClass}:
    return true
  i < s.len and charOk(alt[0], s, opts, i, decode(s, i).r)

proc noStart(t: Token, s: string, opts: GlobOptions, i: int): bool =
  ## True when no alternative of the group `t` can start at `i`.
  for alt in t.alts:
    if altStarts(alt, s, opts, i):
      return false
  true

proc charsEnd(alt: seq[Token], s: string, opts: GlobOptions, i: int): int =
  ## The end of the alternative `alt`, which has characters only, for the
  ## start `i`; -1 when a character is not there. It is what `runTokens`
  ## finds for one start, without its rows.
  var p = i
  for t in alt:
    if p >= s.len:
      return -1
    let (rc, w) = decode(s, p)
    if not charOk(t, s, opts, p, rc):
      return -1
    p += w
  p

proc extEnds(
    t: Token, s: string, opts: GlobOptions, i: int, memo: var Memo
): seq[bool] =
  ## The positions where one occurrence of the group `t` that starts at byte
  ## `i` can end (for ``!`` the group is not the one that is matched).
  if t.plain:
    # Each alternative is a string of characters: its one end is found by a
    # walk, with no row of the length of `s` and nothing to keep.
    result = newSeq[bool](s.len + 1)
    for alt in t.alts:
      if not altStarts(alt, s, opts, i):
        continue
      let e = charsEnd(alt, s, opts, i)
      if e >= 0:
        result[e] = true
    return
  let key = (t.id, i)
  if key in memo.ends:
    return memo.ends[key]
  var init: seq[bool]
  var found = false
  for alt in t.alts:
    if not altStarts(alt, s, opts, i):
      continue
    if init.len == 0:
      init = newSeq[bool](s.len + 1)
      init[i] = true
    let r = runTokens(alt, s, opts, init, memo)
    if not found:
      result = r
      found = true
    else:
      for k in 0 .. s.len:
        if r[k]:
          result[k] = true
  if not found:
    result = newSeq[bool](s.len + 1)
  if memo.bytes + s.len + 1 <= memoBudget:
    memo.bytes += s.len + 1
    memo.ends[key] = result

proc stepChar(
    t: Token,
    s: string,
    opts: GlobOptions,
    cur: seq[bool],
    nxt: var seq[bool],
    lo, hi: int,
) =
  ## A literal, ``?`` or class: one character from each marked start. The
  ## marked starts are all in `lo` .. `hi` and each is on the chain of
  ## characters that `decode` gives from byte 0, so the walk begins at `lo`.
  var i = lo
  while i < s.len and i <= hi:
    let (rc, w) = decode(s, i)
    if cur[i] and charOk(t, s, opts, i, rc):
      nxt[i + w] = true
    i += w

proc stepStar(
    t: Token, s: string, opts: GlobOptions, cur: seq[bool], nxt: var seq[bool]
) =
  ## ``*``, ``**`` inside a segment, a trailing ``/**`` and ``dir/**``.
  let n = s.len
  let dots = goMatchDot in opts
  var src = cur
  if t.kind == tkGlobTail:
    # "dir/**": the directory itself, or a slash and everything below
    src = newSeq[bool](n + 1)
    for i in 0 ..< n:
      if cur[i] and s[i] == '/':
        src[i + 1] = true
    for i in 0 .. n:
      if cur[i]:
        nxt[i] = true
  var active = false
  var i = 0
  while true:
    if src[i]:
      active = true
    if active:
      nxt[i] = true
    if i >= n:
      break
    if active and (
      (t.kind == tkStar and s[i] == '/') or (not dots and leadingDot(s, i))
    ):
      active = false
    i += decode(s, i).w

proc stepDirs(s: string, opts: GlobOptions, cur: seq[bool], nxt: var seq[bool]) =
  ## ``**/`` as a whole segment: zero or more directories.
  let n = s.len
  let dots = goMatchDot in opts
  for i in 0 ..< n:
    if cur[i]:
      nxt[i] = true
    if nxt[i] and s[i] != '/' and (dots or s[i] != '.'):
      let q = s.find('/', i)
      if q > i:
        nxt[q + 1] = true
  if cur[n]:
    nxt[n] = true

proc stepNot(
    t: Token,
    s: string,
    opts: GlobOptions,
    cur: seq[bool],
    nxt: var seq[bool],
    memo: var Memo,
) =
  ## ``!(a|b)``: any text of one segment that is not one of the alternatives.
  ## A start where no alternative can begin gives the whole text of the
  ## segment; those starts are done together in one pass, as for ``*``.
  let dots = goMatchDot in opts
  var free = newSeq[bool](s.len + 1)
  var anyFree = false
  for i in 0 .. s.len:
    if not cur[i]:
      continue
    if noStart(t, s, opts, i):
      free[i] = true
      anyFree = true
      continue
    let m = extEnds(t, s, opts, i, memo)
    var e = i
    while true:
      if not m[e]:
        nxt[e] = true
      if e >= s.len or s[e] == '/' or (e == i and not dots and leadingDot(s, i)):
        break
      e += decode(s, e).w
  if anyFree:
    stepStar(Token(kind: tkStar), s, opts, free, nxt)

proc stepRepeat(
    t: Token,
    s: string,
    opts: GlobOptions,
    cur: seq[bool],
    nxt: var seq[bool],
    memo: var Memo,
) =
  ## ``*(a)`` and ``+(a)``: every start is tried once.
  let n = s.len
  var done = newSeq[bool](n + 1)
  var work: seq[int]
  for i in 0 .. n:
    if cur[i]:
      if t.mode == '*':
        nxt[i] = true
      done[i] = true
      work.add i
  while work.len > 0:
    let i = work.pop()
    if noStart(t, s, opts, i):
      continue
    let m = extEnds(t, s, opts, i, memo)
    for k in 0 .. n:
      if m[k]:
        nxt[k] = true
        if not done[k]:
          done[k] = true
          work.add k

proc stepExt(
    t: Token,
    s: string,
    opts: GlobOptions,
    cur: seq[bool],
    nxt: var seq[bool],
    memo: var Memo,
) =
  ## A group ``@(a|b)``, ``?(a|b)``, ``*(a|b)``, ``+(a|b)`` or ``!(a|b)``.
  case t.mode
  of '!':
    stepNot(t, s, opts, cur, nxt, memo)
  of '@', '?':
    for i in 0 .. s.len:
      if not cur[i]:
        continue
      if t.mode == '?':
        nxt[i] = true
      if noStart(t, s, opts, i):
        continue
      let m = extEnds(t, s, opts, i, memo)
      for k in 0 .. s.len:
        if m[k]:
          nxt[k] = true
  else:
    stepRepeat(t, s, opts, cur, nxt, memo)

proc runTokens(
    toks: seq[Token], s: string, opts: GlobOptions, init: seq[bool], memo: var Memo
): seq[bool] =
  ## `init[i]` says that the match may start at byte `i`; the result says at
  ## which bytes the tokens can end. Each token makes the next row from the
  ## present one, so the time is tokens times length (a group ``@(..)`` adds
  ## one run of its own tokens for each start, kept in `memo`).
  let n = s.len
  var cur = init
  var nxt = newSeq[bool](n + 1)
  var lo = 0
  var hi = n
  (lo, hi) = markedRange(cur, 0, n)
  if lo < 0:
    return newSeq[bool](n + 1)
  for t in toks:
    zeroMem(addr nxt[0], n + 1)
    case t.kind
    of tkLit, tkAny, tkClass:
      stepChar(t, s, opts, cur, nxt, lo, hi)
    of tkStar, tkDeepStar, tkGlobRest, tkGlobTail:
      stepStar(t, s, opts, cur, nxt)
    of tkGlobDirs:
      stepDirs(s, opts, cur, nxt)
    of tkExt:
      stepExt(t, s, opts, cur, nxt, memo)
    swap(cur, nxt)
    # a character token moves each mark by at most 4 bytes to the right
    let top =
      if t.kind in {tkLit, tkAny, tkClass}:
        min(n, hi + 4)
      else:
        n
    let bottom = if t.kind in {tkLit, tkAny, tkClass}: lo else: 0
    (lo, hi) = markedRange(cur, bottom, top)
    if lo < 0:
      return newSeq[bool](n + 1)
  cur

proc matchTokens(toks: seq[Token], s: string, opts: GlobOptions): bool =
  ## Match the whole of `s` with `toks`.
  var init = newSeq[bool](s.len + 1)
  init[0] = true
  var memo: Memo
  runTokens(toks, s, opts, init, memo)[s.len]

proc match*(g: Glob, s: string): bool =
  ## True when the whole string `s` matches the compiled pattern.
  for alt in g.alts:
    if matchTokens(alt, s, g.opts):
      return true
  false

proc globMatch*(pattern, s: string, opts: GlobOptions = {}): bool =
  ## True when the whole string `s` matches `pattern`.
  ## Raises `GlobError` for a pattern that cannot be used.
  compileGlob(pattern, opts).match(s)

proc globMatchAny*(
    patterns: openArray[string], s: string, opts: GlobOptions = {}
): bool =
  ## True when `s` matches at least one of `patterns`.
  for p in patterns:
    if globMatch(p, s, opts):
      return true
  false

proc compileGlobSet*(patterns: openArray[string], opts: GlobOptions = {}): GlobSet =
  ## Compile a list of patterns. A pattern that starts with ``!`` is an
  ## exclusion (``!*.c``); a leading ``!(`` is a group, not an exclusion
  ## (unless `goNoExtglob`), and ``\!`` is a literal ``!``. Raises `GlobError`
  ## for a pattern that cannot be used.
  for p in patterns:
    let negated =
      p.len > 0 and p[0] == '!' and
      not (goNoExtglob notin opts and p.len > 1 and p[1] == '(')
    if negated:
      result.excludes.add compileGlob(p[1 .. ^1], opts)
    else:
      result.includes.add compileGlob(p, opts)

proc match*(g: GlobSet, s: string): bool =
  ## True when `s` matches at least one include pattern (any string, when
  ## there is none) and no exclude pattern. The order of the list does not
  ## matter.
  var included = g.includes.len == 0
  for inc in g.includes:
    if inc.match(s):
      included = true
      break
  if not included:
    return false
  for exc in g.excludes:
    if exc.match(s):
      return false
  true

proc globMatchList*(
    patterns: openArray[string], s: string, opts: GlobOptions = {}
): bool =
  ## `compileGlobSet(patterns, opts).match(s)`: includes and ``!`` excludes.
  compileGlobSet(patterns, opts).match(s)

proc globEscape*(s: string): string =
  ## `s` with every special character escaped, so that as a pattern it
  ## matches only `s` itself.
  for c in s:
    if c in {'\\', '*', '?', '[', ']', '{', '}', ',', '(', ')', '|', '@', '!', '+'}:
      result.add '\\'
    result.add c
