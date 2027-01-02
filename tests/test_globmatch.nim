## Tests of globmatch. The result is written as JUnit XML to the file named
## by the environment variable GLOBMATCH_JUNIT (default
## build/junit-test_globmatch.xml); the console output is for a person.
import std/[unittest, os, strutils, random, times, streams]
import globmatch

let junit = getEnv("GLOBMATCH_JUNIT", "build/junit-test_globmatch.xml")
createDir(parentDir(junit))
# std/unittest does not close the report by itself: see the last line.
let junitFormatter = newJUnitOutputFormatter(newFileStream(junit, fmWrite))
addOutputFormatter(junitFormatter)

template yes(pat, s: string, o: GlobOptions = {}) =
  check globMatch(pat, s, o)

template no(pat, s: string, o: GlobOptions = {}) =
  check not globMatch(pat, s, o)

suite "basic wildcards":
  test "literal":
    yes "abc", "abc"
    no "abc", "abd"
    no "abc", "abcd"
    no "abc", ""
    yes "", ""
    no "", "a"
  test "star":
    yes "*", ""
    yes "*.nim", "main.nim"
    yes "a*b", "ab"
    yes "a*b", "axxb"
    no "a*b", "axxbc"
    yes "*a*b*", "xxaxxbxx"
  test "star does not cross a slash":
    no "*", "a/b"
    no "src/*.nim", "src/app/main.nim"
    yes "src/*.nim", "src/main.nim"
  test "question mark":
    yes "?", "a"
    no "?", ""
    no "?", "ab"
    no "?", "/"
    yes "a?c", "abc"
  test "question mark is one whole UTF-8 character":
    yes "?", "é"
    yes "?", "日"
    no "?", "日本"
    yes "a?b", "aéb"
    yes "日*", "日本語"

suite "invalid UTF-8":
  # Found by the fuzzer: a sequence cut by the end of the string made the
  # matcher read past the end (tests/fuzz/crashes/).
  test "cut sequence at the end":
    yes "**", "[\xD0\xB0-\xD1\x97\x8F\xE6", {goMatchDot}
    yes "*", "a\xE6"
    yes "a?", "a\xE6"
    no "a?", "a\xE6b"
    yes "a??", "a\xE6b"
  test "stray bytes are characters of their own":
    yes "?", "\x80"
    yes "?", "\xFF"
    yes "\xFF", "\xFF"
    no "[\xC3\xA9]", "\xC3" # a class holds é, not the byte C3
  test "overlong and surrogates are not characters":
    no "?", "\xC0\xAF"
    no "?", "\xED\xA0\x80"
    yes "???", "\xED\xA0\x80" # three stray bytes
    yes "??", "\xC0\xAF"

suite "classes":
  test "set and range":
    yes "[abc]", "b"
    no "[abc]", "d"
    yes "[a-z]x", "qx"
    no "[a-z]x", "Qx"
  test "negation":
    yes "[!abc]", "d"
    no "[!abc]", "a"
    yes "[^abc]", "d"
    no "[^abc]", "b"
    no "[!a]", "/"
  test "closing bracket first is a member":
    yes "[]a]", "]"
    yes "[]a]", "a"
    yes "[!]a]", "b"
    no "[!]a]", "]"
  test "dash at the end is a member":
    yes "[a-]", "-"
    yes "[a-]", "a"
  test "posix classes":
    yes "[[:digit:]]", "7"
    no "[[:digit:]]", "x"
    yes "[[:alpha:][:digit:]_]*", "a1_"
    yes "[[:upper:]]", "Q"
    no "[[:upper:]]", "q"
    yes "[[:space:]]", " "
    yes "[[:xdigit:]]", "f"
    yes "[[:punct:]]", "!"
  test "unicode range":
    yes "[а-я]", "ж"
    no "[а-я]", "Ж"
  test "unterminated class is a plain bracket":
    yes "[abc", "[abc"
    no "[abc", "a"
  test "bad patterns raise":
    expect GlobError:
      discard globMatch("[z-a]", "a")
    expect GlobError:
      discard globMatch("[[:nope:]]", "a")

suite "escapes":
  test "backslash":
    yes "\\*", "*"
    no "\\*", "a"
    yes "a\\?b", "a?b"
    no "a\\?b", "axb"
    yes "\\[a]", "[a]"
    yes "\\{a,b}", "{a,b}"
    yes "a\\\\b", "a\\b"
  test "globEscape":
    for s in [
      "a*b", "x[1]", "{a,b}", "q?", "back\\slash", "plain", "a,b", "@(a|b)", "!(x)",
      "+(a)", ")", "a)b|c",
    ]:
      check globMatch(globEscape(s), s)
    no globEscape("a*b"), "axb"

suite "globstar":
  test "directories in the middle may be empty":
    yes "src/**/x.nim", "src/x.nim"
    yes "src/**/x.nim", "src/a/x.nim"
    yes "src/**/x.nim", "src/a/b/c/x.nim"
    no "src/**/x.nim", "src/a/b/c/y.nim"
    no "src/**/x.nim", "srcx.nim"
  test "at the start":
    yes "**/a", "a"
    yes "**/a", "x/a"
    yes "**/a", "x/y/a"
    no "**/a", "xa"
    no "**/a", "x/ya"
  test "at the end: the directory itself and everything below":
    yes "src/**", "src/a"
    yes "src/**", "src/a/b/c"
    yes "src/**", "src/"
    yes "src/**", "src"
    no "src/**", "srcx/a"
    no "src/**", "srcx"
    no "src/**", "src/.git/x"
    yes "src/**", "src/.git/x", {goMatchDot}
    yes "/**", "/a/b"
    no "/**", "a"
  test "alone":
    yes "**", ""
    yes "**", "a/b/c"
  test "inside a segment it matches any characters, slash included":
    yes "a**b", "axxb"
    yes "a**b", "a/b"
    yes "a**b", "ax/y/zb"
    no "a**b", "a/.x/b" # still not a leading dot
    yes "a**b", "a/.x/b", {goMatchDot}
    yes "**x", "a/b/x"
    yes "x**", "x/a/b"
    yes "a**/b", "ax/y/b"
    yes "src/**.nim", "src/a/b/c.nim"
    no "a**b", "a/b", {goNoGlobstar}
  test "two globstars":
    yes "**/a/**/b", "a/b"
    yes "**/a/**/b", "x/a/y/z/b"
    no "**/a/**/b", "x/y/b"
  test "no globstar option":
    no "a/**/b", "a/b", {goNoGlobstar}
    yes "a/**/b", "a/x/b", {goNoGlobstar}
    no "a/**/b", "a/x/y/b", {goNoGlobstar}

suite "braces":
  test "alternatives":
    yes "{a,b}", "a"
    yes "{a,b}", "b"
    no "{a,b}", "c"
    yes "*.{nim,nims}", "x.nims"
    no "*.{nim,nims}", "x.nimble"
    yes "{src,tests}/**/*.nim", "tests/a/b.nim"
  test "empty alternative":
    yes "a{,b}c", "ac"
    yes "a{,b}c", "abc"
  test "nested":
    yes "{a,b{c,d}}", "bd"
    yes "{a,b{c,d}}", "a"
    no "{a,b{c,d}}", "bx"
  test "several groups":
    yes "{a,b}-{1,2}", "b-2"
    no "{a,b}-{1,2}", "c-2"
  test "without a comma, unbalanced, or escaped they are plain":
    yes "{a}", "{a}"
    yes "{a", "{a"
    yes "a}", "a}"
    yes "\\{a,b\\}", "{a,b}"
  test "a class hides braces":
    yes "[{,}]", ","
    yes "[{,}]", "{"
  test "option":
    yes "{a,b}", "{a,b}", {goNoBraces}
    no "{a,b}", "a", {goNoBraces}
  test "too many alternatives":
    expect GlobError:
      discard compileGlob("{a,b}{a,b}{a,b}{a,b}{a,b}{a,b}{a,b}{a,b}{a,b}{a,b}{a,b}")

suite "numeric ranges":
  test "up, down, step, padding":
    yes "f{1..3}", "f2"
    no "f{1..3}", "f4"
    yes "f{3..1}", "f1"
    yes "f{-2..2}", "f-1"
    yes "f{01..10}", "f07"
    no "f{01..10}", "f7"
    yes "f{1..10..3}", "f7"
    no "f{1..10..3}", "f8"
    yes "f{1..3}.{c,h}", "f3.h"
  test "not a range stays plain":
    yes "{a..c}", "{a..c}"
    yes "{1..}", "{1..}"
    yes "{1..3", "{1..3"
    yes "{1..3..0}", "{1..3..0}"
    yes "{1..3}", "{1..3}", {goNoBraces}
  test "too long a range raises":
    expect GlobError:
      discard compileGlob("{1..5000}")

suite "extended groups":
  test "at most one, exactly one":
    yes "@(a|b)", "a"
    yes "@(a|b)", "b"
    no "@(a|b)", "c"
    no "@(a|b)", ""
    yes "x.@(nim|nims)", "x.nims"
    no "x.@(nim|nims)", "x.nimble"
    yes "?(a)b", "b"
    yes "?(a)b", "ab"
    no "?(a)b", "aab"
  test "repeats":
    yes "*(a)", ""
    yes "*(a)", "aaa"
    no "*(a)", "aab"
    yes "+(a|b)", "abba"
    no "+(a|b)", ""
    yes "x*(ab)y", "xababy"
    no "x*(ab)y", "xabay"
    yes "+(a*)", "aab"
  test "not":
    yes "!(a)", "b"
    yes "!(a)", ""
    no "!(a)", "a"
    yes "!(a)b", "xb"
    no "!(a)b", "ab"
    yes "!(a)b", "b"
    yes "!(*.c).h", "x.h"
    yes "!(a|b)", "c"
    no "!(a|b)", "b"
    no "!(a)", "x/y"
    no "!(a)", ".env"
    yes "!(a)", ".env", {goMatchDot}
  test "nested and with other syntax":
    yes "@(a|b@(c|d))", "bd"
    no "@(a|b@(c|d))", "bx"
    yes "src/**/*.@(nim|nims)", "src/a/b.nims"
    yes "@({a,b}x|c)", "bx"
    yes "@([0-9]|x)", "7"
    yes "@(a|)b", "b"
    yes "@(\\)|x)", ")" # escaped paren is a plain character
  test "plain when not closed, or switched off":
    yes "@(a", "@(a"
    yes "a(b)", "a(b)"
    yes "@(a|b)", "@(a|b)", {goNoExtglob}
    yes "*(a)", "x(a)", {goNoExtglob}
  test "case":
    yes "@(Foo|BAR)", "bar", {goIgnoreCase}
  test "nesting too deep raises":
    expect GlobError:
      discard compileGlob("@(@(@(@(a))))")
    discard compileGlob("@(@(@(a)))")

suite "dots":
  test "wildcards skip a leading dot":
    no "*", ".env"
    no "?env", ".env"
    no "[.]env", ".env"
    no "*/x", ".git/x"
    no "src/*", "src/.hidden"
    no "**/x", ".git/x"
    no "src/**", "src/.git/x"
    yes "*", "a.b"
    yes "a/*", "a/b.c"
  test "a dot in the pattern matches":
    yes ".*", ".env"
    yes ".env", ".env"
    yes ".git/*", ".git/x"
    yes "*/.git", "a/.git"
  test "option":
    yes "*", ".env", {goMatchDot}
    yes "**/x", ".git/x", {goMatchDot}
    yes "src/**", "src/.git/x", {goMatchDot}

suite "case":
  test "ignore case":
    no "ABC", "abc"
    yes "ABC", "abc", {goIgnoreCase}
    yes "[a-c]", "B", {goIgnoreCase}
    yes "{Foo,Bar}.nim", "bar.NIM", {goIgnoreCase}
    yes "Ж", "ж", {goIgnoreCase}

suite "api":
  test "compile once":
    let g = compileGlob("**/*.{nim,nims}")
    check g.match("a/b/c.nim")
    check g.match("c.nims")
    check not g.match("c.txt")
  test "match any":
    check globMatchAny(["*.c", "*.h"], "x.h")
    check not globMatchAny(["*.c", "*.h"], "x.o")
    check not globMatchAny(newSeq[string](), "x")

suite "exclusions":
  test "include and exclude":
    check globMatchList(["**/*.nim", "!**/test_*"], "src/a.nim")
    check not globMatchList(["**/*.nim", "!**/test_*"], "src/test_a.nim")
    check not globMatchList(["**/*.nim", "!**/test_*"], "src/a.c")
  test "order does not matter":
    check not globMatchList(["!**/test_*", "**/*.nim"], "src/test_a.nim")
    check globMatchList(["!**/test_*", "**/*.nim"], "src/a.nim")
  test "only exclusions: everything else matches":
    check globMatchList(["!*.c"], "x.h")
    check not globMatchList(["!*.c"], "x.c")
    check globMatchList(["!*.c", "!*.h"], "x.nim")
    check not globMatchList(["!*.c", "!*.h"], "x.h")
  test "no patterns: everything matches":
    check globMatchList(newSeq[string](), "x")
  test "several includes and excludes":
    let g = compileGlobSet(["*.c", "*.h", "!gen_*", "!*_old.*"])
    check g.match("a.c")
    check g.match("a.h")
    check not g.match("gen_a.c")
    check not g.match("a_old.h")
    check not g.match("a.o")
  test "a group or an escape is not an exclusion":
    check globMatchList(["!(a)b"], "xb")
    check not globMatchList(["!(a)b"], "ab")
    check globMatchList(["\\!a"], "!a")
    check not globMatchList(["\\!a"], "a")
    check not globMatchList(["!(a)"], "(a)", {goNoExtglob}) # an exclusion then
    check globMatchList(["!(a)"], "x", {goNoExtglob})
  test "options apply to every pattern":
    check not globMatchList(["*.NIM", "!A*"], "a.nim", {})
    check not globMatchList(["*.NIM", "!A*"], "a.nim", {goIgnoreCase})
    check globMatchList(["*.NIM", "!B*"], "a.nim", {goIgnoreCase})
  test "bad pattern raises":
    expect GlobError:
      discard compileGlobSet(["a", "![z-a]"])

proc refMatch(p, s: string, i = 0, j = 0): bool =
  ## A plain recursive reference for patterns made of a, b, /, ? and *.
  if i == p.len:
    return j == s.len
  case p[i]
  of '*':
    var k = j
    while true:
      if refMatch(p, s, i + 1, k):
        return true
      if k >= s.len or s[k] == '/':
        return false
      inc k
  of '?':
    return j < s.len and s[j] != '/' and refMatch(p, s, i + 1, j + 1)
  else:
    return j < s.len and s[j] == p[i] and refMatch(p, s, i + 1, j + 1)

suite "against a reference":
  test "random patterns of a b / ? *":
    var rng = initRand(20261217)
    var matched = 0
    for _ in 0 ..< 20000:
      var p, s: string
      for _ in 0 ..< rng.rand(1 .. 7):
        p.add "ab/?*"[rng.rand(0 .. 4)]
      for _ in 0 ..< rng.rand(0 .. 7):
        s.add "ab/"[rng.rand(0 .. 2)]
      # "**" is a globstar in globmatch and a plain star in the reference
      if "**" in p:
        continue
      let want = refMatch(p, s)
      if want:
        inc matched
      check globMatch(p, s) == want
    check matched > 500 # the test really had matches to compare

suite "groups that start with a character":
  # an alternative whose first token is a character is not run at a start
  # where that character is not found; the answers must not change
  test "literal, ?, class and case at the start of an alternative":
    check globMatch("@(ab|cd)e", "abe")
    check globMatch("@(ab|cd)e", "cde")
    check not globMatch("@(ab|cd)e", "ace")
    check not globMatch("@(ab|cd)e", "ab")
    check globMatch("x@(?b|[c-d]d)e", "xzbe")
    check globMatch("x@(?b|[c-d]d)e", "xdde")
    check not globMatch("x@(?b|[c-d]d)e", "xede")
    check globMatch("@(AB|cd)e", "abe", {goIgnoreCase})
    check not globMatch("@(AB|cd)e", "abe")
    check not globMatch("@(a|b)", "")
    check globMatch("!(a?|bc)", "ad") == false
    check globMatch("!(a?|bc)", "xy")
    check globMatch("?(.a|b)c", ".ac", {goMatchDot})
    check not globMatch("?(?a|b)c", ".ac")
    check globMatch("@(é|e)x", "éx")
    check not globMatch("@(é|e)x", "\xc3x")

  test "! group at starts where no alternative can begin":
    # the starts without a possible alternative are done in one pass: the
    # segment rules (a slash ends the text, a leading dot) must stay
    check globMatch("!(ab)c", "xc")
    check globMatch("!(ab)c", "c")
    check globMatch("!(ab)c", "abxc")
    check not globMatch("!(ab)c", "abc")
    check not globMatch("!(ab)c", "x/c")
    check globMatch("d/!(ab)", "d/xyz")
    check not globMatch("d/!(ab)", "d/ab")
    check not globMatch("d/!(ab)", "d/x/y")
    check not globMatch("!(ab)", ".x")
    check globMatch("!(ab)", ".x", {goMatchDot})
    check globMatch("d/!(ab)", "d/")
    check not globMatch("!(ab)", "ab")
    check globMatch("!(a?|[x-z]b)", "q")
    check not globMatch("!(a?|[x-z]b)", "zb")
    check globMatch("x!(é)y", "xzy")
    check globMatch("x!(é)y", "x\xffy")

suite "time":
  test "many wildcards do not take exponential time":
    let t0 = cpuTime()
    check not globMatch("a*a*a*a*a*a*a*a*a*a*a*b", 'a'.repeat(5000))
    check not globMatch("*a*a*a*a*a*a*a*a*a*a*b*", 'a'.repeat(5000))
    var pat = "**/".repeat(200) & "x"
    check not globMatch(pat, "a/".repeat(2000))
    check globMatch(pat, "a/".repeat(2000) & "x")
    var pat2 = "**/*a*/".repeat(60) & "b"
    check not globMatch(pat2, "a/".repeat(2000))
    var pat3 = "a**".repeat(200) & "b" # ** inside a segment, many times
    check not globMatch(pat3, "a/".repeat(2000))
    check globMatch(pat3, "a/".repeat(2000) & "b")
    check not globMatch("*(a|b)*(a|b)c", "ab".repeat(300))
    check globMatch("+(a|b)", "ab".repeat(300))
    check cpuTime() - t0 < 10.0 # a sanity bound; it takes well under 1 s

  test "nested groups do not take a power of the nesting of time":
    # Before the groups kept their results, "*(*(*(a)))c" took 11 s and
    # "+(+(+(a|b)))c" 20 s on 400 characters (found by the fuzzer on 2026-12-26;
    # the input is in tests/fuzz/crashes/nested-groups-slow). The run under
    # coverage (gcov, no optimisation) is the slowest: 400 characters took
    # 10 s there with the fix (measured 2026-12-26), so the test uses 200.
    let t0 = cpuTime()
    let s = 'a'.repeat(200) & "b"
    check not globMatch("*(*(*(a)))c", s)
    check not globMatch("+(+(+(a|b)))c", s)
    check not globMatch("?(?(?(a)))c", s)
    check globMatch("*(*(*(a)))b", s)
    check globMatch("+(+(+(a|b)))b", s)
    check globMatch("@(*(a)|b)*(a)b", s)
    check cpuTime() - t0 < 5.0
      # well under 5 s in every build; the old code is far over it

  test "many alternatives with groups that can start anywhere stay cheap":
    # The input of the fuzz run of 2026-12-31 (tests/fuzz/crashes/
    # groups-dense-alternatives-slow): byte 0 is the options, then the
    # pattern, a 0 byte and the subject. The pattern has 400 alternatives, each
    # a "!(...)" group followed by a "?(...)" group that can start at each
    # of the 263 bytes of the subject. One match took 0.6 to 1.1 s under the
    # sanitizers of the fuzz run, and one unit of the target makes five, so
    # it passed the 5 s limit of the run; it takes about 0.25 s now. The bound
    # below only catches a gross loss: the replay of the saved crashes by
    # tools/fuzz.py, under the sanitizers, is the guard of the time.
    let data = readFile(
      currentSourcePath().parentDir / "fuzz" / "crashes" /
        "groups-dense-alternatives-slow"
    )
    check data.len == 402
    check (byte(data[0]) and 1) != 0
    let sep = data.find('\0', 1)
    check sep > 0
    let pattern = data[1 ..< sep]
    let subject = data[sep + 1 ..< data.len]
    let t0 = cpuTime()
    let g = compileGlob(pattern, {goMatchDot})
    check not g.match(subject)
    check not globMatch(pattern, subject, {goMatchDot})
    check not globMatchList([pattern], subject, {goMatchDot})
    check cpuTime() - t0 < 5.0

junitFormatter.close()
