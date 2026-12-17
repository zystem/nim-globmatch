# Changelog

All notable changes. The format follows [Keep a Changelog](https://keepachangelog.com/en/1.1.0/); versions follow [Semantic Versioning](https://semver.org/).

Each release lists the vulnerabilities it fixes that were publicly known. None so far.

## [Unreleased]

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
