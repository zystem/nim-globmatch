# Changelog

All notable changes. The format follows [Keep a Changelog](https://keepachangelog.com/en/1.1.0/); versions follow [Semantic Versioning](https://semver.org/).

Each release lists the vulnerabilities it fixes that were publicly known. None so far.

## [Unreleased]

### Changed

- CI: the Scorecard, DCO, short fuzz run and release workflows are the shared workflows of zystem/ci v0.1.1 (the library's release is only its signed tag); Renovate replaces Dependabot; `tools/dco.py` is removed.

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
