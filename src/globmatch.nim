## globmatch: a glob pattern matcher written in plain Nim.
##
## No C library, no regular expressions, no recursion over the pattern: a
## pattern is compiled into tokens and matched with a table over the input,
## so the time is O(tokens * input length) for every pattern. A pattern such as
## ``a*a*a*a*a*b`` cannot make the matcher run for ever.
##
## Syntax:
##
## =============  =========================================================
## ``?``          one character (a whole UTF-8 sequence), never ``/``
## ``*``          zero or more characters, never ``/``
## ``**/``        zero or more directories (only as a whole path segment)
## ``/**``        everything below (only as a whole last path segment)
## ``[abc]``      one character of the set; ranges ``[a-z]``
## ``[!abc]``     one character not in the set (``[^abc]`` is the same)
## ``[[:digit:]]``  a POSIX class: alpha digit alnum upper lower space
##                punct xdigit
## ``{a,b}``      alternatives; they may be nested: ``{a,b{c,d}}``
## ``\x``         the character ``x`` itself
## =============  =========================================================
##
## Rules that follow the shell and ``.gitignore`` use:
##
## * ``?``, ``*`` and a class never match ``/``, and they do not match a dot
##   at the start of a path segment unless ``goMatchDot`` is set. A dot written
##   in the pattern always matches.
## * ``**`` that is not a whole path segment (``a**b``) is the same as ``*``.
## * An unterminated ``[`` or ``{`` and a ``{...}`` without a comma are plain
##   characters.
## * Matching is on the whole string, not on a part of it.

import std/[unicode, strutils]

type
  GlobOption* = enum
    ## One setting of a match; `GlobOptions` is a set of them.
    goMatchDot    ## wildcards also match a dot at the start of a segment
    goIgnoreCase  ## compare letters without regard to case (Unicode simple case)
    goNoBraces    ## ``{a,b}`` is not special
    goNoGlobstar  ## ``**`` is the same as ``*``

  GlobOptions* = set[GlobOption]
    ## The settings of a match; the default `{}` is the plain shell-style rules.

  GlobError* = object of ValueError
    ## A pattern that cannot be compiled: an empty range such as ``[z-a]``,
    ## an unknown ``[:name:]`` class, or more than `maxAlternatives` results
    ## of ``{a,b}``.

  TokKind = enum
    tkLit, tkAny, tkClass, tkStar, tkGlobDirs, tkGlobRest

  ClassItem = tuple[lo, hi: int]

  Token = object
    case kind: TokKind
    of tkLit:
      ch: int
    of tkClass:
      items: seq[ClassItem]
      negate: bool
    else:
      discard

  Glob* = object
    ## A compiled pattern. Compile once with `compileGlob`, match many times.
    alts: seq[seq[Token]]
    opts: GlobOptions

const
  maxAlternatives* = 1024
    ## The largest number of patterns that ``{a,b}`` may expand to.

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
    if r >= 0x800 and (r < 0xD800 or r > 0xDFFF): return (r, 3)
  if b >= 0xF0 and b <= 0xF4 and cont(1) and cont(2) and cont(3):
    let r = ((b and 0x07) shl 18) or (low(1) shl 12) or (low(2) shl 6) or low(3)
    if r >= 0x10000 and r <= 0x10FFFF: return (r, 4)
  (0x110000 + b, 1)

# ---------------------------------------------------------------- brace expansion

proc classEnd(p: string, start: int): int =
  ## Index of the ``]`` that closes the class opened at `start`, or -1.
  var j = start + 1
  if j < p.len and p[j] in {'!', '^'}: inc j
  if j < p.len and p[j] == ']': inc j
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
      i = if e < 0: i + 1 else: e + 1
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
          if depth == 0: break
        of ',':
          if depth == 1: commas.add j
        else:
          discard
        inc j
      if j < p.len and depth == 0 and commas.len > 0:
        let prefix = p[0 ..< i]
        let suffix = p[j + 1 .. ^1]
        var bounds = @[i + 1]
        for c in commas: bounds.add c + 1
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
    raise newException(GlobError,
      "the pattern expands to more than " & $maxAlternatives & " alternatives")
  result = @[p]

# ---------------------------------------------------------------- compiling

proc addPosixClass(items: var seq[ClassItem], name: string) =
  ## Add the ranges of the POSIX class `name` (ASCII only) to `items`.
  case name
  of "alpha": items.add (int('a'), int('z')); items.add (int('A'), int('Z'))
  of "digit": items.add (int('0'), int('9'))
  of "alnum":
    items.add (int('a'), int('z')); items.add (int('A'), int('Z'))
    items.add (int('0'), int('9'))
  of "upper": items.add (int('A'), int('Z'))
  of "lower": items.add (int('a'), int('z'))
  of "space": items.add (9, 13); items.add (32, 32)
  of "punct":
    items.add (33, 47); items.add (58, 64); items.add (91, 96); items.add (123, 126)
  of "xdigit":
    items.add (int('0'), int('9')); items.add (int('a'), int('f'))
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
    if p[i] == '\\' and i + 1 < e: inc i
    let (lo, lw) = decode(p, i)
    i += lw
    first = false
    if i + 1 < e and p[i] == '-':
      inc i
      if p[i] == '\\' and i + 1 < e: inc i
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
  if goIgnoreCase in opts: int(toLower(Rune(c))) else: c

proc tokenize(p: string, opts: GlobOptions): seq[Token] =
  ## Turn one pattern, with no braces left, into tokens.
  var i = 0
  while i < p.len:
    case p[i]
    of '\\':
      if i + 1 < p.len: inc i
      let (r, w) = decode(p, i)
      result.add Token(kind: tkLit, ch: fold(r, opts))
      i += w
    of '?':
      result.add Token(kind: tkAny)
      inc i
    of '*':
      let segStart = result.len == 0 or
        (result[^1].kind == tkLit and result[^1].ch == int('/'))
      var n = 0
      while i < p.len and p[i] == '*':
        inc n
        inc i
      if n >= 2 and segStart and goNoGlobstar notin opts:
        if i == p.len:
          result.add Token(kind: tkGlobRest)
          continue
        elif p[i] == '/':
          inc i
          result.add Token(kind: tkGlobDirs)
          continue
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

proc compileGlob*(pattern: string, opts: GlobOptions = {}): Glob =
  ## Compile `pattern`. Raises `GlobError` for a pattern that cannot be used.
  result.opts = opts
  var patterns: seq[string]
  if goNoBraces in opts:
    patterns = @[pattern]
  else:
    var count = 0
    patterns = expandBraces(pattern, count)
  for p in patterns:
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
    if (c >= it.lo and c <= it.hi) or
       (ignoreCase and ((int(toLower(r)) >= it.lo and int(toLower(r)) <= it.hi) or
                        (int(toUpper(r)) >= it.lo and int(toUpper(r)) <= it.hi))):
      hit = true
      break
  hit != t.negate

proc matchTokens(toks: seq[Token], s: string, opts: GlobOptions): bool =
  ## Match the whole of `s` with `toks`. `cur[i]` says that the tokens so far
  ## can end exactly at byte `i`; each token makes the next row from it, so the
  ## time is tokens times length.
  let n = s.len
  let dots = goMatchDot in opts
  let ic = goIgnoreCase in opts
  var cur = newSeq[bool](n + 1)
  var nxt = newSeq[bool](n + 1)
  cur[0] = true
  for t in toks:
    for k in 0 .. n: nxt[k] = false
    case t.kind
    of tkLit, tkAny, tkClass:
      var i = 0
      while i < n:
        let (rc, w) = decode(s, i)
        if cur[i]:
          let r = Rune(rc)
          var ok = false
          case t.kind
          of tkLit:
            ok = (if ic: int(toLower(r)) else: int(r)) == t.ch
          of tkAny:
            ok = s[i] != '/' and (dots or not leadingDot(s, i))
          else:
            ok = s[i] != '/' and (dots or not leadingDot(s, i)) and
                 classHas(t, r, ic)
          if ok: nxt[i + w] = true
        i += w
    of tkStar, tkGlobRest:
      var active = false
      var i = 0
      while true:
        if cur[i]: active = true
        if active: nxt[i] = true
        if i >= n: break
        if active and ((t.kind == tkStar and s[i] == '/') or
                       (not dots and leadingDot(s, i))):
          active = false
        i += decode(s, i).w
    of tkGlobDirs:
      for i in 0 ..< n:
        if cur[i]: nxt[i] = true
        if nxt[i] and s[i] != '/' and (dots or s[i] != '.'):
          let q = s.find('/', i)
          if q > i: nxt[q + 1] = true
      if cur[n]: nxt[n] = true
    swap(cur, nxt)
    var any = false
    for k in 0 .. n:
      if cur[k]:
        any = true
        break
    if not any: return false
  cur[n]

proc match*(g: Glob, s: string): bool =
  ## True when the whole string `s` matches the compiled pattern.
  for alt in g.alts:
    if matchTokens(alt, s, g.opts): return true
  false

proc globMatch*(pattern, s: string, opts: GlobOptions = {}): bool =
  ## True when the whole string `s` matches `pattern`.
  ## Raises `GlobError` for a pattern that cannot be used.
  compileGlob(pattern, opts).match(s)

proc globMatchAny*(patterns: openArray[string], s: string,
                   opts: GlobOptions = {}): bool =
  ## True when `s` matches at least one of `patterns`.
  for p in patterns:
    if globMatch(p, s, opts): return true
  false

proc globEscape*(s: string): string =
  ## `s` with every special character escaped, so that as a pattern it
  ## matches only `s` itself.
  for c in s:
    if c in {'\\', '*', '?', '[', ']', '{', '}', ','}: result.add '\\'
    result.add c
