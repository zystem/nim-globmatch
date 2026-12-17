# globmatch

[![OpenSSF Best Practices](https://www.bestpractices.dev/projects/18313/badge)](https://www.bestpractices.dev/projects/18313)

A glob pattern matcher for Nim, written in plain Nim: `**`, `{a,b}`, character classes, UTF-8, and a time that never explodes.

## When to use it, and when not

Use it to match a string (a path, a file name, an artifact name) against a shell-style pattern, on any system Nim runs on, with `**` and `{a,b}`.

Do not use it:

- to walk a directory: it only compares strings, it does not read the disk;
- when you need exactly what the C library's `fnmatch()` does: see [nim-posixglob](https://github.com/zystem/nim-posixglob), a thin wrapper over it;
- for Bash extended patterns `@(a|b)`, `!(a)`: they are not supported (see "Not supported").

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
| `/**` | everything below: `src/**` matches `src/` and `src/a/b`, but not `src` |
| `[abc]` `[a-z]` | one character of the set or the range |
| `[!abc]` `[^abc]` | one character not in the set |
| `[[:digit:]]` | a POSIX class: `alpha digit alnum upper lower space punct xdigit` |
| `{a,b}` | alternatives; they nest: `{a,b{c,d}}` |
| `\x` | the character `x` itself |

Rules:

- `?`, `*` and classes never match `/`.
- They do not match a dot at the start of a path segment (`.env`, `a/.git`) unless `goMatchDot` is set. A dot written in the pattern always matches.
- `**` is special only as a whole path segment. `a**b` is the same as `a*b`.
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

## API

| Procedure | |
|---|---|
| `globMatch(pattern, s, opts = {}): bool` | match one string |
| `compileGlob(pattern, opts = {}): Glob` | compile once |
| `match(g: Glob, s): bool` | match a compiled pattern |
| `globMatchAny(patterns, s, opts = {}): bool` | true if any pattern matches |
| `globEscape(s): string` | a pattern that matches only `s` |

A pattern that cannot be used raises `GlobError` (a `ValueError`): an empty range such as `[z-a]`, an unknown class such as `[[:nope:]]`, or a `{a,b}` that expands to more than 1024 patterns (`maxAlternatives`). A pattern that is merely odd, such as `[abc`, is not an error.

## Install and dependencies

The package is installed with `nimble install` (above) or by adding `requires "https://github.com/zystem/nim-globmatch"` to a `.nimble` file. It has one requirement, in [globmatch.nimble](globmatch.nimble): `nim >= 1.6.0`. It has no other dependency and nothing of its own is copied in. There is nothing to configure: no build variable and no install prefix.

## Time

`{a,b}` is expanded when the pattern is compiled (at most 1024 results). Each result is matched with a table over the input, so the time is the number of tokens times the length of the input. It does not depend on how many wildcards there are. The tests include `a*a*...*b` against 5000 `a`, and 200 times `**/` followed by `x` against 2000 segments; both take well under a second.

## Not supported

`@(a|b)`, `!(a)`, `?(a)`, `*(a)`, `+(a)`; numeric ranges `{1..3}`; equivalence classes `[[=a=]]` and collating symbols `[[.a.]]`; Windows backslash as a separator. Case-insensitive matching uses simple case folding of single characters, not full folding (`ß` does not match `SS`).

## Tests

```sh
nimble test
```

The result is written as JUnit XML to `build/junit-test_globmatch.xml` (set `GLOBMATCH_JUNIT` to choose another file). The tests cover every rule above, compare 20000 random patterns with a plain recursive reference matcher, and check the running time.

Run on 2026-12-17 on Linux amd64, Nim 2.4.0: 41 test cases, 0 failures. The tests themselves are not run under AddressSanitizer; the fuzz target is (see below). Not run: other systems, constant-time checks (the matcher handles no secrets).

CI ([.github/workflows/ci.yml](.github/workflows/ci.yml)) runs the tests on every pull request, on every push to `main` and once a week, with Nim 1.6.x (the oldest version the package claims) and the stable Nim, on Linux. [tools/check_junit.py](tools/check_junit.py) reads the JUnit XML and fails the job when the report is missing, is not closed, has fewer than 30 cases, or has a failure, an error or a skipped case. The report is kept as a build artifact. On GitHub (2026-12-17, pull requests 2 to 5) the test jobs pass on Nim 1.6.x and on the stable Nim; the `analyze` job runs nimalyzer (see CONTRIBUTING.md).

## Fuzzing

[tests/fuzz/fuzz_match.nim](tests/fuzz/fuzz_match.nim) is a libFuzzer target (clang, with AddressSanitizer and UBSan). It compiles the pattern and matches the string through the same functions a user calls, and checks that nothing but `GlobError` is raised, that a compiled pattern and `globMatch` agree, that `globEscape(s)` matches `s`, and that `**` matches any string. This is the plain form of a target: there is no second implementation to compare with (the tests compare with a reference for a part of the syntax).

```sh
python3 -I tools/fuzz.py 120     # builds with nim and clang, fuzzes for 120 seconds
```

It starts from the seeds in [tests/fuzz/corpus](tests/fuzz/corpus) and the saved crashes in [tests/fuzz/crashes](tests/fuzz/crashes), and writes `build/junit-fuzz.xml`. A crash input goes to `build/fuzz-crashes/`: mend the code and add the input to `tests/fuzz/crashes/`.

The first run (2026-12-17) found a real fault within seconds: a string that ends in a UTF-8 sequence cut short made the matcher read past the end. It is mended (a strict decoder: a byte that does not start a well-formed sequence is a character of its own) and has regression tests. After the fix: 363888 runs in 121 s, no crash. CI ([fuzz.yml](.github/workflows/fuzz.yml)) fuzzes 120 s on every pull request (it passed on pull requests 4 and 5) and 3 hours every week (the weekly run has not run yet: not run). Not run: OSS-Fuzz or ClusterFuzzLite, other systems.

## Contributing, changes, security

Documents: [architecture](docs/architecture.md) (how it works, explanation), [security](docs/security.md) (requirements for the user, threat model, assurance case), [ROADMAP.md](ROADMAP.md), [GOVERNANCE.md](GOVERNANCE.md) (who decides, roles, status: maintained), [CODE_OF_CONDUCT.md](CODE_OF_CONDUCT.md), [docs/releasing.md](docs/releasing.md) (signed tags and how to verify one).

[CONTRIBUTING.md](CONTRIBUTING.md) says how to change the code (a change in behaviour comes with a test) and which checks run, including the static analysis with [nimalyzer](https://github.com/thindil/nimalyzer) (`nimalyzer.cfg`). [CHANGELOG.md](CHANGELOG.md) lists the changes of each release. [SECURITY.md](SECURITY.md) says how to report a vulnerability privately.

## Licence

MIT, see [LICENSE](LICENSE).
