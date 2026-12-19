# Security

What the library promises about security, what it does not, and why it is believed. For reporting a vulnerability see [SECURITY.md](../SECURITY.md). This page also serves as the assurance case.

## Requirements for the user

- **The library handles no secrets.** It compares strings. It does no cryptography and no network or file access. Do not use it as an access control by itself: a pattern that selects what a user may read is a policy, and its correctness is yours.
- **A pattern from an untrusted source** can raise `GlobError` (a bad range or class, too many alternatives, groups nested too deep): catch it. Its cost is bounded: `{a,b}` expands to at most 1024 patterns and each is matched in time of (tokens × length of the string); groups such as `@(a|b)` add a power of the length for each level of nesting, and at most 3 levels are allowed (`maxExtDepth`), so the worst case is the 4th power of the length of the string. A long pattern from an attacker still costs time in proportion to its length times the string's; limit both if they are untrusted.
- **A string from an untrusted source** may hold any bytes. They are never read past the end and never raise; invalid UTF-8 matches by the rules in the README.
- **The match is of the whole string**, with the dot rule (a leading dot is not matched by wildcards unless `goMatchDot`) and the slash rule (`*`, `?`, classes never match `/`). `..` and symbolic links are not understood: the library does not look at the disk. Normalise a path before you match it, if the result decides anything about security.

## Threat model

| Threat | Countermeasure | Evidence |
|---|---|---|
| A hostile pattern makes matching take exponential time | No backtracking; a table over the input; expansion capped at 1024 | the time tests in `tests/test_globmatch.nim` |
| A hostile string makes the matcher read past its end | Strict UTF-8 `decode` that never reads beyond the string; bounds checks of Nim are on in the tests, and the fuzz target (built with `-d:danger`, so without them) runs under AddressSanitizer instead | the fuzz target with AddressSanitizer and UBSan; the saved crash `tests/fuzz/crashes/cut-sequence-at-end` and its regression tests |
| A hostile pattern uses a lot of memory | The expansion count is checked before the results are built; classes and tokens grow with the pattern only | the "too many alternatives" test |
| A wrong answer for a documented rule | A test for each rule; a reference matcher on random patterns; the fuzz target checks that a compiled pattern and `globMatch` agree and that `globEscape(s)` matches `s` | `nimble test`, `tools/fuzz.py` |
| A weakness in a dependency | There is none: no dependency but the Nim standard library | `globmatch.nimble` |
| A compromised build or release | Actions are pinned by hash and updated by Dependabot; the jobs have the least permissions; the release is a tag and has no binary | `.github/workflows/`, `.github/dependabot.yml` |

## Secure design principles

- **Least privilege**: the code needs no file, network, process or environment access, and the workflows have `contents: read` unless a job needs more.
- **Economy of mechanism**: one module of about 400 lines, no dependency, no C code.
- **Fail closed**: a pattern that cannot be used raises `GlobError`; it is never read as "match everything".
- **Complete mediation / input validation**: every pattern passes through `expandBraces` and `tokenize`, every string through `decode`; there is no second path.
- **Open design**: the rules and the time bound are public, in the README and the architecture page.

## Common weaknesses (OWASP Top 10 and CWE Top 25 that could apply to a string library)

| Weakness | Why it does not apply, or how it is held |
|---|---|
| Out-of-bounds read or write (CWE-125, CWE-787) | Nim bounds checks are on in the tests, AddressSanitizer watches the fuzz target (built with `-d:danger`); the one fault found (a cut UTF-8 sequence) was mended and has regression tests |
| Uncontrolled resource use (CWE-400, CWE-407, CWE-1333) | Linear time and a cap on expansion, with tests |
| Injection (CWE-78, 79, 89) | The library builds no command, query or page |
| Cryptographic and credential problems (CWE-327, 798, 306) | There is no cryptography, no credential and no authentication |
| Unsafe deserialisation, SSRF, path traversal as such | No file or network access and no deserialisation; path handling is the caller's (see "Requirements for the user") |

## What was and was not run

Run on 2026-12-17: the tests (41 cases), the fuzz target with AddressSanitizer and UBSan (363888 runs in 121 s, no crash after the fix), nimalyzer, the line coverage measure. Not run: a review by a person other than the author, a third-party security audit, OSS-Fuzz, a dynamic analysis tool beyond the sanitizers.
