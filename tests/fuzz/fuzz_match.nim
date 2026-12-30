## libFuzzer target of globmatch (built by tools/fuzz.py with clang).
##
## Input layout: byte 0 selects the options, then the pattern, a 0 byte, and
## the subject string. The target calls the same entry points as a user and
## checks invariants:
##   * compileGlob raises only GlobError, never another exception or a crash;
##   * a compiled pattern and globMatch give the same answer, twice;
##   * globEscape(s) as a pattern matches s itself, with every option;
##   * "**" with goMatchDot matches any string, and "a**b" matches "a" & s & "b".
## It is the plain form of a target for a matcher with no second
## implementation; a differential target against a reference is in the tests.
import globmatch

proc NimMain() {.importc.}

var started = false

proc opts(b: byte): GlobOptions =
  if (b and 1) != 0:
    result.incl goMatchDot
  if (b and 2) != 0:
    result.incl goIgnoreCase
  if (b and 4) != 0:
    result.incl goNoBraces
  if (b and 8) != 0:
    result.incl goNoGlobstar

proc LLVMFuzzerTestOneInput(
    data: ptr UncheckedArray[byte], size: csize_t
): cint {.exportc, cdecl.} =
  if not started:
    NimMain()
    started = true
  if size == 0:
    return 0
  let n = int(size)
  let o = opts(data[0])
  var sep = n
  for i in 1 ..< n:
    if data[i] == 0:
      sep = i
      break
  var pattern = newString(max(0, sep - 1))
  for i in 1 ..< sep:
    pattern[i - 1] = char(data[i])
  var subject = newString(max(0, n - sep - 1))
  for i in sep + 1 ..< n:
    subject[i - sep - 1] = char(data[i])

  try:
    if pattern.len > 0 and pattern[0] != '!':
      doAssert globMatchList([pattern], subject, o) == globMatch(pattern, subject, o)
    let g = compileGlob(pattern, o)
    let a = g.match(subject)
    doAssert a == g.match(subject)
    doAssert a == globMatch(pattern, subject, o)
  except GlobError:
    discard

  doAssert globMatch(globEscape(subject), subject, o)
  doAssert globMatch("**", subject, {goMatchDot})
  doAssert globMatch("a**b", "a" & subject & "b", {goMatchDot})
  doAssert globMatch("@(" & globEscape(subject) & "|x)", subject)
  doAssert globMatch("*(" & globEscape(subject) & ")", subject)
  doAssert globMatch("*(" & globEscape(subject) & ")", "")
  var ascii = true
  for c in subject:
    if ord(c) >= 0x80:
      ascii = false
  # a doubled invalid UTF-8 string can decode differently from its halves
  if ascii:
    doAssert globMatch("*(" & globEscape(subject) & ")", subject & subject)
  0
