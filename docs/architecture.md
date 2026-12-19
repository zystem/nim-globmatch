# Architecture

This page is an explanation: how `src/globmatch.nim` is built and why. The behaviour is in the [README](../README.md).

The library is one module with no dependency except the Nim standard library (`unicode`, `strutils`). It reads no file, opens no socket and starts no process.

## The path of a call

```text
pattern --expandBraces--> patterns without {} --tokenize--> tokens --matchTokens(s)--> bool
```

1. **`expandBraces`** turns `a{b,c}d` into `abd` and `acd`, nested groups too. It counts the results and raises `GlobError` above `maxAlternatives` (1024), so the cost of a pattern is bounded before any matching. A `[...]` class hides its braces, `\{` is plain, and `{a}` without a comma is plain.
2. **`tokenize`** reads one expanded pattern into tokens: a literal character (`tkLit`), `?` (`tkAny`), a class (`tkClass`, with ranges, negation and POSIX classes, made by `parseClass`), `*` (`tkStar`), `**` inside a segment (`tkDeepStar`, any characters including `/`), the two forms of `**` as a whole path segment (`tkGlobDirs` for `**/`, `tkGlobTail` for a trailing `dir/**`, which also matches `dir`; `tkGlobRest` for a `/**` with nothing before it), and a group `@(a|b)`, `?()`, `*()`, `+()`, `!()` (`tkExt`, with its own tokens for each alternative). Numeric ranges `{1..3}` are expanded with the braces. With `goIgnoreCase` characters are folded to lower case here.
3. **`matchTokens`** compares the tokens with the string. It keeps one row of booleans for the byte positions of the string where the tokens so far can end, and builds the next row from it for each token. There is no recursion and no backtracking, so the time is the number of tokens times the length of the string.
4. **`compileGlob`** does steps 1 and 2 once and keeps the result (`Glob`); `match` does step 3; `globMatch` is both in one call; `globMatchAny` tries several patterns; `globEscape` writes a pattern that matches only a given string.

## Characters

The string is read by `decode`, a strict UTF-8 decoder: it accepts only well-formed sequences (no overlong form, no surrogate, nothing above U+10FFFF, no sequence cut by the end of the string). Any other byte is one character of its own, outside the Unicode range, so it matches only itself, a `?` or a `*`. This is the rule that the fuzzer made necessary (see the changelog); it means no byte of the input is ever read past the end.

## Why it is shaped so

- **Linear time**: a glob matcher that backtracks over `*` can take exponential time on a hostile pattern or string. The row-by-row table has no such case, and the tests check it (`a*a*...*b` against 5000 `a`).
- **No C library**: the library works wherever Nim does and does not depend on the locale of the system, as `fnmatch()` does.
- **Expansion first**: braces are the only feature that multiplies work, so they are expanded and capped up front, and everything after works on plain patterns.

## Tests and checks

`tests/test_globmatch.nim` (rules, a reference matcher on 20000 random patterns, time), `tests/fuzz/` (libFuzzer target, seeds, saved crashes), nimalyzer, and line coverage by `tools/coverage.py`. CI runs all of them; see [CONTRIBUTING.md](../CONTRIBUTING.md).
