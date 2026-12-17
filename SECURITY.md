# Security policy

## Reporting a vulnerability

Do not open a public issue. Use GitHub's private reporting:
<https://github.com/zystem/nim-globmatch/security/advisories/new>

Say which version you used, the pattern and the input, and what happened. A report gets a first answer within 7 days (one maintainer: this is a goal, not a promise).

## What happens to a report

1. The maintainer confirms the report privately (goal: within 7 days) and says whether it counts (see below).
2. The fix is made in a private branch of the advisory, with a regression test; the reporter may check it.
3. A release with the fix is made, the changelog says in its "Security" section what was fixed, and the advisory is published with a CVE when GitHub assigns one. The goal is to publish within 90 days of the report; a reporter who needs more or less time says so.
4. The reporter is credited by name in the advisory and the changelog, unless they ask not to be.

Every report gets an answer, also when it is not a vulnerability. No vulnerability has been reported so far (2026-12-17), so no report has been credited yet.

## What counts

The matcher handles no secrets. A fault that matters here: a pattern or an input that makes it run for much longer than the documented time (tokens times length), crash, or give a wrong answer for a documented rule.

## Supported versions

Only the latest release.
