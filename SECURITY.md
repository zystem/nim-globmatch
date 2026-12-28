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

## Supported versions and how long

Only the latest release gets fixes, including security fixes. When a new release is made, the one before it no longer receives security updates, and the changelog says so for the release that ends. If the project is abandoned, the README and [GOVERNANCE.md](GOVERNANCE.md) say so, and the last release is the last to get security updates. A vulnerability in the latest release is fixed with the goal given above, whatever its age.

## Published data on vulnerabilities

Each fixed vulnerability is published as a GitHub security advisory of this repository (with a CVE when GitHub assigns one) and named in the "Security" section of the changelog, with the versions affected and the version fixed. No vulnerability has been found so far (2026-12-17), so there is no advisory yet.

## Verifying a release

A release is a tag of source: the library builds no binary, so there is no file to sign or to attach. Release tags are signed with the maintainer's SSH key (`git tag -s`). `v0.1.1` and `v0.2.0` are signed; `v0.0.1` and `v0.1.0` are not. The public keys are in [docs/allowed_signers](docs/allowed_signers): the owner's (ed25519, fingerprint `SHA256:lW4afK66UsIcTD4xXiwz2vutEsLvEYqYk+pTx+MuPHo`) and the second maintainer's (ed25519, fingerprint `SHA256:CJ6sDaGpNVxXxgfEprcfe2dzmDGtEaJmmhc2vsnVSgU`; no tag has been signed with it yet: not run). To check a tag:

```sh
git clone https://github.com/zystem/nim-globmatch && cd nim-globmatch
git -c gpg.ssh.allowedSignersFile=docs/allowed_signers tag -v v0.2.0
```

On 2026-12-20 this printed `Good "git" signature for zystem with ED25519 key SHA256:lW4afK66UsIcTD4xXiwz2vutEsLvEYqYk+pTx+MuPHo`, then the tag data (`tag v0.2.0`, `globmatch 0.2.0`). Compare the fingerprint with the one on the maintainer's GitHub profile when the key is listed there as a signing key: the file in the repository is only as trustworthy as the repository. More in [docs/releasing.md](docs/releasing.md).

## Secrets

The project holds no secret: the workflows use only the automatic `GITHUB_TOKEN`, with the least permissions, and no key, token or password is stored in the repository or in its settings (checked 2026-12-17: 0 Actions secrets). GitHub secret scanning and push protection are on. If a secret is ever needed, it is kept only as an encrypted Actions secret, never in the tree or in a log, and it is replaced at once when it may have leaked (a report of a leaked secret goes through the private channel above). The release signing key is a private key held by the maintainer; it is never put in the repository (the public key is in [docs/allowed_signers](docs/allowed_signers)).

## Findings in dependencies

The package depends only on the Nim compiler and its standard library. The CI uses GitHub Actions, pinned by hash. Policy:

- Each pull request is checked by the dependency review job, which fails on a known vulnerability of any severity in a dependency that the change adds or updates (it reads the dependency graph of GitHub, which covers the Actions of the workflows).
- Renovate opens a pull request for a new version of an Action, and keeps each one pinned by hash, on Mondays before 06:00 UTC (`renovate.json`). Dependabot did this until 2026-12-21; it does not read nimble files, and Renovate was chosen instead. It also keeps the base image of `tools/fuzz/Dockerfile` pinned by digest and the Nim image there (`ghcr.io/zystem/nim-upstream`, a mirror of the official Debian image, by tag and digest; nim-lang.org is not downloaded from). Renovate has not made any update pull request yet: not run.
- A known vulnerability (or a licence that is not compatible with MIT) in a dependency is fixed or removed within 30 days of the report, and before the next release; a release is not made while a finding is open.
- A finding is never silenced: the check is not switched off, and a suppression needs its reason written next to it.
- Nim itself: CI builds with Nim 1.6.x and with the stable Nim every week.
