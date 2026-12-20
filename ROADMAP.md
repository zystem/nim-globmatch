# Roadmap

What is planned for the next twelve months, from 2026-12-17. It is a plan, not a promise; the changelog says what was released. One maintainer sets the order.

## Next

- Keep the matcher correct and linear: every fuzz finding is mended and becomes a regression test.
- Keep the weekly 3-hour fuzz run on the maintainer's Buildbot, then move it to CiNim, and read each result.
- Reach the OpenSSF Best Practices silver level and the baseline levels (project 18313).
- A release `0.2.0` when the next change in behaviour is ready.

## Maybe, if someone needs it

- A differential fuzz target against a second implementation, if a suitable one exists in Nim.
- A mode with a time or work limit for patterns from untrusted users, if a user asks for it (the time is already bounded by tokens times length).
- Numeric ranges `{1..3}` (see "Not supported" in the README).

## Not planned

- Walking directories: the library compares strings only.
- Bash extended patterns `@(a|b)`, `!(a)`, and the `fnmatch()` of the C library (see [nim-posixglob](https://github.com/zystem/nim-posixglob)).
- Full Unicode case folding and Windows backslash as a separator.
- A dependency on a C library or on any other package.
