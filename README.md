# globmatch

[![OpenSSF Best Practices](https://www.bestpractices.dev/projects/18313/badge)](https://www.bestpractices.dev/projects/18313)

A glob pattern matcher for Nim, written in plain Nim: `**`, `{a,b}`, character classes, UTF-8, and a time that never explodes.

## When to use it, and when not

Use it to match a string (a path, a file name, an artifact name) against a shell-style pattern, on any system Nim runs on, with `**` and `{a,b}`.

Do not use it:

- to walk a directory: it only compares strings, it does not read the disk;
- when you need exactly what the C library's `fnmatch()` does: see [nim-posixglob](https://github.com/zystem/nim-posixglob), a thin wrapper over it;
- for the `.gitignore` rule that the last line wins (see "Not supported"); `globMatchList` has exclusions, but the order does not matter.

## Try it

```sh
nimble install https://github.com/zystem/nim-globmatch
```

```nim
import globmatch

echo globMatch("src/**/*.nim", "src/a/b/main.nim")   # true
echo globMatch("src/**/*.nim", "src/main.nim")       # true: ** may be empty
echo globMatch("*.{nim,nims}", "config.nims")        # true
echo globMatch("*", "a/b")                           # false: * stops at /
echo globMatch("*", ".env")                          # false: a leading dot
echo globMatch("*", ".env", {goMatchDot})            # true
```

Compile once and match many times:

```nim
let g = compileGlob("**/*.{c,h}")
echo g.match("include/a.h")   # true
```

Output of [examples/basic.nim](examples/basic.nim) (run on 2026-12-17, Nim 2.4.0, Linux amd64):

```text
true
true
true
false
false
true
a.c true
include/a.h true
a.o false
```

## Syntax

| Pattern | Matches |
|---|---|
| `?` | one character (a whole UTF-8 sequence), never `/` |
| `*` | zero or more characters, never `/` |
| `**/` | zero or more directories: `src/**/x` matches `src/x` and `src/a/b/x` |
| `/**` | the directory and everything below: `src/**` matches `src`, `src/` and `src/a/b` |
| `[abc]` `[a-z]` | one character of the set or the range |
| `[!abc]` `[^abc]` | one character not in the set |
| `[[:digit:]]` | a POSIX class: `alpha digit alnum upper lower space punct xdigit` |
| `{a,b}` | alternatives; they nest: `{a,b{c,d}}` |
| `{1..3}` | integers: `{3..1}`, `{01..10}` (padded), `{1..10..3}` (step) |
| `@(a\|b)` | exactly one of the alternatives (they nest) |
| `?(a\|b)` `*(a\|b)` `+(a\|b)` | none or one; any number; one or more |
| `!(a\|b)` | anything within a segment that is none of the alternatives: `!(*.c).h` |
| `\x` | the character `x` itself |

Rules:

- `?`, `*` and classes never match `/`.
- They do not match a dot at the start of a path segment (`.env`, `a/.git`) unless `goMatchDot` is set. A dot written in the pattern always matches.
- `**` matches across `/` everywhere: as a whole segment (`**/`, `/**`) it is directories; inside a segment (`a**b`, `**x`, `x**`) it is any characters, `/` included, so `a**b` matches `a/b`. With `goNoGlobstar` it is the same as `*`.
- An unterminated `[` or `{`, and `{a}` with no comma, are plain characters.
- The whole string must match, not a part of it.
- Matching is by Unicode characters; classes and ranges work on code points (`[а-я]`).

## Options

`GlobOptions` is a set; the default is empty.

| Option | Effect |
|---|---|
| `goMatchDot` | wildcards also match a dot at the start of a segment |
| `goIgnoreCase` | compare letters without regard to case (Unicode simple case folding) |
| `goNoBraces` | `{a,b}` is not special |
| `goNoGlobstar` | `**` is the same as `*` |
| `goNoExtglob` | `@(a|b)`, `!(a)` and the like are plain characters |

## API

| Procedure | |
|---|---|
| `globMatch(pattern, s, opts = {}): bool` | match one string |
| `compileGlob(pattern, opts = {}): Glob` | compile once |
| `match(g: Glob, s): bool` | match a compiled pattern |
| `globMatchAny(patterns, s, opts = {}): bool` | true if any pattern matches |
| `globMatchList(patterns, s, opts = {}): bool` | includes and `!` exclusions: see below |
| `compileGlobSet(patterns, opts = {}): GlobSet` | compile a list once; `match(set, s)` |
| `globEscape(s): string` | a pattern that matches only `s` |

A list may hold exclusions: a pattern that starts with `!` (`!**/test_*`). A string matches when it matches at least one ordinary pattern and no exclusion; with only exclusions, everything else matches. The order does not matter (it is not `.gitignore`, where the last line wins). `!(a)` at the start is a group, and `\\!a` is a literal `!a`.

```nim
echo globMatchList(["**/*.nim", "!**/test_*"], "src/a.nim")        # true
echo globMatchList(["**/*.nim", "!**/test_*"], "src/test_a.nim")   # false
```

A pattern that cannot be used raises `GlobError` (a `ValueError`): an empty range such as `[z-a]`, an unknown class such as `[[:nope:]]`, or a `{a,b}` or `{1..9}` that expands to more than 1024 patterns (`maxAlternatives`), or groups `@(...)` nested more than 3 deep (`maxExtDepth`). A pattern that is merely odd, such as `[abc`, is not an error.

## Install and dependencies

The package is installed with `nimble install` (above) or by adding `requires "https://github.com/zystem/nim-globmatch"` to a `.nimble` file. It has one requirement, in [globmatch.nimble](globmatch.nimble): `nim >= 1.6.0`. It has no other dependency and nothing of its own is copied in. There is nothing to configure: no build variable and no install prefix.

## Time

`{a,b}` is expanded when the pattern is compiled (at most 1024 results). Each result is matched with a table over the input, so the time is the number of tokens times the length of the input. It does not depend on how many wildcards there are. A group such as `@(a|b)` or `*(a)` runs its own tokens once for each place where it can start, so a pattern with groups takes the input length to the power of the nesting depth plus one (at most 3 deep, so at most the 4th power); the tests include `*(a|b)*(a|b)c` against 600 characters. The tests include `a*a*...*b` against 5000 `a`, and 200 times `**/` followed by `x` against 2000 segments; both take well under a second.

## Not supported

`.gitignore`'s rule that the last line wins and that a later pattern can bring back a path (use `globMatchList`: the order does not matter); letter ranges `{a..c}`; equivalence classes `[[=a=]]` and collating symbols `[[.a.]]`; Windows backslash as a separator. Case-insensitive matching uses simple case folding of single characters, not full folding (`ß` does not match `SS`).

## Tests

```sh
nimble test
```

The result is written as JUnit XML to `build/junit-test_globmatch.xml` (set `GLOBMATCH_JUNIT` to choose another file). The tests cover every rule above, compare 20000 random patterns with a plain recursive reference matcher, and check the running time.

Run on 2026-12-19 on Linux amd64, Nim 2.4.0: 59 test cases, 0 failures, 88.81% of the lines of `src/globmatch.nim` executed. Not run on Nim 1.6.x locally (CI does). The tests themselves are not run under AddressSanitizer; the fuzz target is (see below). Not run: other systems, constant-time checks (the matcher handles no secrets).

CI ([.github/workflows/ci.yml](.github/workflows/ci.yml)) runs the tests on every pull request, on every push to `main` and once a week, with Nim 1.6.x (the oldest version the package claims) and the stable Nim, on Linux. [tools/check_junit.py](tools/check_junit.py) reads the JUnit XML and fails the job when the report is missing, is not closed, has fewer than 30 cases, or has a failure, an error or a skipped case. The report is kept as a build artifact. On GitHub (2026-12-17, pull requests 2 to 5) the test jobs pass on Nim 1.6.x and on the stable Nim; the `analyze` job runs nimalyzer (see CONTRIBUTING.md). The `static` job runs [tools/static.py](tools/static.py): the clang static analyzer (checkers `core`, `unix`, `security`) on the C file that Nim makes of `src/globmatch.nim`; it reads the findings from the analyzer's plist output and drops, and counts, only the warning that `memcpy` and `memset` lack the optional C11 Annex K variants. This is an analysis of the generated C, not of the Nim source: no analyzer for Nim with rules for common vulnerabilities exists that we know of. A canary, a C file with a real null dereference, must be reported, or the job fails. Run on 2026-12-20, Nim 2.4.0, clang 18, Linux amd64: 1 C file, 0 findings, 2 known warnings dropped, canary found. Not run: other clang versions, a check that the noise filter does not drop a real `memcpy` fault. The [nim-analyzer](.github/workflows/nim-analyzer.yml) workflow runs the analyser of the same name (the shared workflow of zystem/ci v0.1.3; image `ghcr.io/zystem/nim-analyzer` pinned by digest) on `src/globmatch.nim` with its own Nim 2.4.2, and sends SARIF to code scanning. Run locally on 2026-12-27, Linux amd64, image 0.2.0: exit code 0, 14 test cases in the JUnit XML, 0 failed. Not run: the analyser with Nim 1.6 (it checks with 2.4.2 only; the tests on 1.6.x are in `ci.yml`).

## Fuzzing

[tests/fuzz/fuzz_match.nim](tests/fuzz/fuzz_match.nim) is a libFuzzer target (clang, with AddressSanitizer and UBSan). It compiles the pattern and matches the string through the same functions a user calls, and checks that nothing but `GlobError` is raised, that a compiled pattern and `globMatch` agree, that `globEscape(s)` matches `s`, and that `**` matches any string. This is the plain form of a target: there is no second implementation to compare with (the tests compare with a reference for a part of the syntax).

```sh
python3 -I tools/fuzz.py --seconds 120     # builds with nim and clang, fuzzes for 120 seconds
```

The flags are the same in every repository: `--seconds N`, `--corpus DIR` (default `build/fuzz-corpus`), `--crashes DIR` (default `build/fuzz-crashes`), `--cache DIR` (default `build/cache`; the compiler's cache, which may be wiped at any time), `--junit FILE` (default `build/junit-fuzz.xml`). The corpus is kept in `DIR/fuzz_match/`, merged at the end so it stays small, and started from the seeds in [tests/fuzz/corpus](tests/fuzz/corpus) only when that folder is empty. The saved crashes in [tests/fuzz/crashes](tests/fuzz/crashes) are replayed each time. The JUnit file has one case with the properties `seconds_requested`, `seconds_measured`, `execs` and `corpus_files`. The exit code is 0 only when nothing crashed and at least 90 % of the seconds were measured. After a crash or a timeout libFuzzer does not print its final count, so `execs` is the last status line (`#N`); [tests/tools/test_fuzz.py](tests/tools/test_fuzz.py) checks that (found on 2026-12-20: a run on Buildbot, the earlier runner (removed on 2026-12-27), that timed out reported `execs` 0 after half an hour). A crash input goes to `build/fuzz-crashes/fuzz_match/`: mend the code and add the input to `tests/fuzz/crashes/`.

The same target is also built for [ClusterFuzzLite](https://google.github.io/clusterfuzzlite/) ([.clusterfuzzlite/](.clusterfuzzlite), [tools/clusterfuzzlite.py](tools/clusterfuzzlite.py), workflow [cflite.yml](.github/workflows/cflite.yml)), with the sanitizers address and undefined: it runs for 120 seconds on a pull request that changes the matcher, the target or this setup, and keeps no corpus. It is there because the OpenSSF Scorecard check "Fuzzing" recognises ClusterFuzzLite and not `tools/fuzz.py`; it is not a required check. The check that decides a merge is `fuzz / tools/fuzz.py`, and the long run with a corpus is on CiNim. The build script was run on 2026-12-29 in a clang 21 image for both sanitizers (19 seed files, 3000 runs each, no crash); the image of ClusterFuzzLite itself has not been built outside GitHub: not run.

The first run (2026-12-17) found a real fault within seconds: a string that ends in a UTF-8 sequence cut short made the matcher read past the end. It is mended (a strict decoder: a byte that does not start a well-formed sequence is a character of its own) and has regression tests. After the fix: 363888 runs in 121 s, no crash. The second round (2026-12-19, with groups and ranges) found two things at once: `globEscape` did not escape `( ) | @ ! +`, and a fuzz invariant was wrong for doubled invalid UTF-8; both are mended and their inputs are in `tests/fuzz/crashes/`. After that: 35238 runs in 122 s, no crash. CI ([fuzz.yml](.github/workflows/fuzz.yml)) fuzzes 120 s on every pull request (it passed on pull requests 4 and 5) and the same script runs 3 hours every week on the maintainer's Buildbot, with the corpus kept between runs (the first run through `tools/fuzz.py` there, 2026-12-20: 790028 runs in 10802 s, no crash, 1551 corpus files; the last scheduled run on GitHub, 3 hours on 2026-12-20: 1606743 runs, no crash; a run out of turn on GitHub is still possible with `workflow_dispatch`). The Buildbot is temporary and CiNim is to take the job over (not run yet). Not run: OSS-Fuzz or ClusterFuzzLite, other systems.

## Contributing, changes, security

Documents: [architecture](docs/architecture.md) (how it works, explanation), [security](docs/security.md) (requirements for the user, threat model, assurance case), [ROADMAP.md](ROADMAP.md), [GOVERNANCE.md](GOVERNANCE.md) (who decides, roles, status: maintained), [CODE_OF_CONDUCT.md](CODE_OF_CONDUCT.md), [docs/releasing.md](docs/releasing.md) (signed tags and how to verify one).

[CONTRIBUTING.md](CONTRIBUTING.md) says how to change the code (a change in behaviour comes with a test) and which checks run, including the static analysis with [nimalyzer](https://github.com/thindil/nimalyzer) (`nimalyzer.cfg`). [CHANGELOG.md](CHANGELOG.md) lists the changes of each release. [SECURITY.md](SECURITY.md) says how to report a vulnerability privately.

## Licence

MIT, see [LICENSE](LICENSE).
