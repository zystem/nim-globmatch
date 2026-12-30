# Contributing

Thank you for helping. Bugs and ideas go to the issue tracker: <https://github.com/zystem/nim-globmatch/issues>. A vulnerability goes to the private channel in [SECURITY.md](SECURITY.md), not to a public issue.

## Quick start for development

You need Nim 1.6 or newer (<https://nim-lang.org/install.html>) and Python 3. No other package.

```sh
git clone https://github.com/zystem/nim-globmatch
cd nim-globmatch
nimble test      # builds and runs the tests, about 5 seconds
```

It prints only the compiler's messages; the result is the report `build/junit-test_globmatch.xml` (an exit code of 0 and no failure in it). To check it: `python3 -I tools/check_junit.py build/junit-test_globmatch.xml 30` prints `41 test cases, 0 not passed`.

## Change the code

1. Fork, branch from `main`, make the change, open a pull request. One pull request does one thing.
2. **A change in behaviour comes with a test in the same pull request** (policy of the project): a new rule or option gets cases in `tests/test_globmatch.nim`; a fixed bug gets a regression test, and, when the fuzzer found it, its input goes into `tests/fuzz/crashes/`. A pull request without tests for new behaviour is not merged. This is the project's written test policy; the maintainer checks it in each review.
3. A new rule, option or error message also gets its line in the README and in the changelog.
4. Run before you push:

   ```sh
   nimble test                       # 41+ cases; the report is build/junit-test_globmatch.xml
   nph src tests examples            # the code style; CI runs nph v0.7.0 (.github/workflows/nph.yml) and fails on a file it would change
   nimalyzer nimalyzer.cfg           # static analysis, needs: nimble install nimalyzer@0.12.2
   # nim-analyzer runs in CI only (.github/workflows/nim-analyzer.yml); a finding is mended in the code
   python3 -I tools/static.py        # clang static analyzer on the C that Nim makes (needs nim and clang)
   python3 -I tools/fuzz.py --seconds 60       # needs clang with the libFuzzer runtime
   python3 -I tests/tools/test_fuzz.py     # tests of tools/fuzz.py; the report is build/junit-tools.xml
   ```

   ```sh
   python3 -I tools/coverage.py 80   # line coverage of src/globmatch.nim must stay at 80% or more (87% on 2026-12-17)
   ```

   CI runs the same on Nim 1.6.x and stable and fuzzes 120 seconds. All required checks must pass; none is switched off, loosened or skipped to get a pass.

## Coding standard

- Nim's own style, checked by the compiler: `--styleCheck:error` is set in `nim.cfg`, and `nimble test` turns the warnings Deprecated, UnusedImport, ProveInit, UnsafeDefault, UnsafeSetLen and CaseTransition into errors (the compiler has no "all warnings" switch: the list is in `globmatch.nimble`), so these warnings and a style error fail the build.
- Every declaration has a `##` documentation comment (nimalyzer rule `hasDoc all`), and the other rules in `nimalyzer.cfg` hold. A finding is mended in the code, not switched off.
- The matcher stays linear: time is tokens times length. No recursion over the pattern, no backtracking.
- No C library, no new dependency.

## Developer Certificate of Origin (sign-off)

Every commit of a pull request carries a `Signed-off-by` line, which says that you have the right to submit the change under the MIT licence and agree to the Developer Certificate of Origin 1.1 (<https://developercertificate.org>). Add it with `git commit -s`; it looks like `Signed-off-by: Your Name <you@example.com>`, and the email must be the one of the commit's author or committer. CI runs the shared DCO workflow of [zystem/ci](https://github.com/zystem/ci) on every pull request and fails when a commit has no sign-off. To add it to commits you have already made: `git rebase --signoff main`, then push again. Commits of the dependency bots (Renovate, and Dependabot before it) are exempt (a bot certifies nothing); the check prints them.

## Dependencies

The project has no dependency but the Nim compiler and standard library, and a new one is not accepted without a reason written in the pull request (what it does that the standard library does not, its licence, who maintains it). The only external pieces are the GitHub Actions of the workflows: they are chosen from well-known publishers, pinned by commit hash, and tracked by Renovate ([renovate.json](renovate.json)) and the dependency review job (policy for findings: [SECURITY.md](SECURITY.md)). The list of dependencies is in [globmatch.nimble](globmatch.nimble) and in the `uses:` lines of `.github/workflows/`.

## Releases

Releases are signed git tags, see [docs/releasing.md](docs/releasing.md).

## Licence

By contributing you agree that your contribution is licensed under the MIT licence of the project (see [LICENSE](LICENSE)) and you sign off your commits as above.
