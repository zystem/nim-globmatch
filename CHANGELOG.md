# Changelog

All notable changes. The format follows [Keep a Changelog](https://keepachangelog.com/en/1.1.0/); versions follow [Semantic Versioning](https://semver.org/).

Each release lists the vulnerabilities it fixes that were publicly known. None so far.

## [Unreleased]

## [0.2.1] - 2026-12-31

No change of the public API. Groups are faster on the inputs that the weekly fuzz run found slow, and the CI is stricter (the nph code style, nim-analyzer, ClusterFuzzLite).

### Added

- CI: the workflow `nph.yml` (the shared workflow of zystem/ci v0.1.5) checks that `src`, `tests` and `examples` are formatted by nph v0.7.0, on every pull request and every push to `main`; the required check is `nph / nph`. The four Nim files were formatted with nph (no change of behaviour: `nimble test` passes, the output of the library is the same).
- ClusterFuzzLite builds the fuzz target (`.clusterfuzzlite/`, `tools/clusterfuzzlite.py`, workflow `cflite.yml`, address and undefined sanitizers, 120 seconds on a pull request, no corpus), so that the OpenSSF Scorecard check `Fuzzing` can see it. It is not a required check; `tools/fuzz.py` and CiNim stay the fuzz runs that decide. Tests of the build script: `tests/tools/test_clusterfuzzlite.py`.

### Fixed

- A pattern with hundreds of brace alternatives, each with a `!(...)` group followed by a `?(...)` group, was slow: a match of 263 bytes took 0.6 to 1.1 s under the sanitizers of the fuzz run (14.6 s for one unit of the fuzz target, which makes five matches, measured on 2026-12-31 on a loaded laptop), because each group that starts at a byte made its own rows of the length of the text. A group whose alternatives are only characters now finds its end by a walk with no rows, and a run of tokens looks only at the part of the text where a start is marked. The same unit takes 2.2 s. The answers are the same (two runs of 400 000 random pairs of pattern and text compared with the code before the change: no difference in the answers or the errors; the tests pass). Found by the short fuzz run on a pull request on 2026-12-31 (`tests/fuzz/crashes/groups-dense-alternatives-slow`).
- Nested groups were slow: `*(*(*(a)))c` took 11 s and `+(+(+(a|b)))c` 20 s on a 400-byte string, because an outer group worked out an inner group again for each start. A match now keeps what a group found for each start (up to 64 MiB), and `*(*(*(a)))c` takes 0.04 s on the same string. Found by the weekly fuzz run on CiNim on 2026-12-26 (the input is `tests/fuzz/crashes/nested-groups-slow`).
- A group does not run an alternative at a start where its first character (a literal, `?` or a class) is not found. A pattern with 132 brace alternatives, each with a `!(...)` group, took 2.4 s under the sanitizers of the fuzz run and now takes 0.58 s. Found by the weekly fuzz run on CiNim on 2026-12-27 (`tests/fuzz/crashes/groups-many-alternatives-slow`).
- A `!(...)` group, and `@`, `?`, `*` and `+` groups, skip a start where no alternative can begin, and `!(...)` does the text of those starts in one pass instead of one pass for each start. A pattern with 400 brace alternatives, each with a `!(...)` group, took 2.5 s under the sanitizers of the fuzz run and now takes 0.34 s. Found by the weekly fuzz run on CiNim on 2026-12-27 (`tests/fuzz/crashes/groups-400-alternatives-slow`).
- A pattern such as `{a,,,b}` expanded to the same pattern several times and each copy was matched; each pattern is now matched once (the answer is the same).

### Changed

- The image of the short fuzz run is `ubuntu:26.04` with clang 21 (`libclang-rt-21-dev`), not `ubuntu:24.04` with clang 18. Checked on 2026-12-28 in that image: `tools/fuzz.py --seconds 60` ran 6800 times with no crash; the libFuzzer and sanitizer build of Nim 2.4.4 links.
- Renovate opens its pull requests at once, not only before 6am on Monday: the `schedule` line of `renovate.json` is removed (it was copied from a template on 2026-12-24 with no reason written down).
- The docs and the workflow comment say that the weekly fuzz run is on CiNim; Buildbot was removed on 2026-12-27.
- `docs/allowed_signers` has the second maintainer's signing key, so a release tag signed by her is accepted by `git tag -v` and by `release.yml`. Checked with a throwaway key on 2026-12-28 that the name `*` accepts a tag; no tag has been signed with her key yet.
- A compiled Python file (`tools/__pycache__/fuzz.cpython-312.pyc`) was committed by mistake; it is removed from git and `__pycache__/` and `*.pyc` are ignored (the OpenSSF Scorecard check `Binary-Artifacts` found it).
- CI: the Scorecard, DCO, short fuzz run and release workflows are the shared workflows of zystem/ci v0.1.3 (the library's release is only its signed tag); Renovate replaces Dependabot; `tools/dco.py` is removed.
- CI: nim-analyzer (the shared workflow of zystem/ci v0.1.3, the analyser image pinned by digest there) runs on `src/globmatch.nim` on every pull request, every push to `main` and once a week; SARIF goes to code scanning. The required check is `nim-analyzer / nim-analyzer`.
- CI: the four jobs of `ci.yml` take Nim from the mirror `ghcr.io/zystem/nim-upstream` (by tag and digest, `tools/ci_nim.py`), not from nim-lang.org.

## [0.2.0] - 2026-12-19

### Added

- Extended groups `@(a|b)`, `?(a|b)`, `*(a|b)`, `+(a|b)`, `!(a|b)` (nesting up to `maxExtDepth` = 3), and the option `goNoExtglob`.
- `globMatchList`, `compileGlobSet` and `GlobSet`: a list of patterns where a pattern that starts with `!` is an exclusion.
- Integer ranges in braces: `{1..3}`, `{3..1}`, `{01..10}`, `{1..10..3}`.

### Changed

- **Breaking:** `src/**` now also matches `src` itself (it did not).
- **Breaking:** `@(`, `?(`, `*(`, `+(` and `!(` followed by a closed `)` are groups (they were plain characters before); `goNoExtglob` brings the old meaning back.
- **Breaking:** `**` inside a path segment (`a**b`, `**x`, `x**`) now matches any characters including `/` (it was the same as `*`). `**/` and `/**` as a whole segment are as before; `goNoGlobstar` still makes `**` a plain `*`. A leading dot is still not matched without `goMatchDot`.

### Security

- No publicly known vulnerability was fixed in this release.

## [0.1.1] - 2026-12-17

No change in the library code; the tag is signed from this release on (see `docs/releasing.md`; `v0.1.0` is not signed).

### Added
- Developer Certificate of Origin: every commit of a pull request needs `Signed-off-by` (`tools/dco.py`, workflow `dco`); dependency review workflow; policies for support, secrets, dependencies and access in SECURITY.md, CONTRIBUTING.md and GOVERNANCE.md; signed release tags and `docs/allowed_signers`, `docs/releasing.md`.
- Governance, code of conduct, roadmap, architecture and security pages; line coverage check (`tools/coverage.py`, 80% minimum) in CI.

### Security
- No publicly known vulnerability was fixed in this release.

## [0.1.0] - 2026-12-17

First release.

### Added
- Glob matcher in plain Nim: `?`, `*`, `**`, classes, `{a,b}`, escapes, UTF-8, options.
- libFuzzer target, CI (Nim 1.6.x and stable), Scorecard, Dependabot, security policy.
- nimalyzer static analysis in CI.

### Fixed
- A string ending in a cut UTF-8 sequence made the matcher read past the end of its table (found by the fuzzer before any release; no release was affected).

### Security
- No publicly known vulnerability was fixed in this release.
