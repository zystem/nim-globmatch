# Security policy

## Reporting a vulnerability

Do not open a public issue. Use GitHub's private reporting:
<https://github.com/zystem/nim-globmatch/security/advisories/new>

Say which version you used, the pattern and the input, and what happened. A report gets a first answer within 7 days (one maintainer: this is a goal, not a promise).

## What counts

The matcher handles no secrets. A fault that matters here: a pattern or an input that makes it run for much longer than the documented time (tokens times length), crash, or give a wrong answer for a documented rule.

## Supported versions

Only the latest release.
