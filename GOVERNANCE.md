# Governance

## Model

globmatch is a small project with one maintainer who decides. The decision rules are:

- A change is merged when the required checks pass (tests on Nim 1.6.x and stable, the short fuzz run, the sign-off check, the dependency review, the clang static analysis, nim-analyzer, the nph style check; as set in the branch protection of `main` on 2026-12-20; nim-analyzer was added on 2026-12-28, nph on 2026-12-30) and the maintainer agrees. Nobody else's approval is required (see "Reviews" below).
- A change in behaviour comes with a test, a README line and a changelog line (see [CONTRIBUTING.md](CONTRIBUTING.md)).
- A disagreement is settled in the issue or pull request in public; the maintainer has the last word and says why.
- The syntax and the documented time bound (tokens times length) are the contract. A change that breaks them needs a new major version and a line in the changelog.

## Roles

| Role | Who | What they do |
|---|---|---|
| Maintainer | Andrii Zahriadskyi ([@zystem](https://github.com/zystem)) | Decides, merges, makes releases, answers security reports, owns the repository, the OpenSSF badge entry and the package name |
| Contributor | Anyone | Opens issues and pull requests under [CONTRIBUTING.md](CONTRIBUTING.md) and the [code of conduct](CODE_OF_CONDUCT.md) |
| Reporter | Anyone | Reports a vulnerability privately under [SECURITY.md](SECURITY.md) |

A contributor who sends several good changes may be asked to become a maintainer; there is none yet.

## Reviews

The repository has one active author, so a required approval by a second person would block every merge. The required status checks decide instead, and the maintainer reads each change. This is a known limit, not a claim of independent review.

## Access to sensitive resources

Members with access to sensitive resources (the repository settings, the releases, the bestpractices.dev entry), as of 2026-12-20:

| Who | Access | State |
|---|---|---|
| [@zystem](https://github.com/zystem) | owner of the repository, signs the release tags, owns the badge entry | active |
| [@Juliesergienko](https://github.com/Juliesergienko) | write access to the repository (invited 2026-12-17; `gh api repos/zystem/nim-globmatch/collaborators` lists her with `push`, and no invitation is open, checked 2026-12-20) | second maintainer; has not yet made a change here |

There is no secret to share: the workflows use only the automatic `GITHUB_TOKEN`, and no registry key exists. The release signing key is held by the maintainer alone (see [docs/releasing.md](docs/releasing.md)).

## Adding people

A contributor is not given more than read access by default. Before anyone is given write access or more, the maintainer reads their earlier pull requests and reviews (are they careful, do they test, do they follow the code of conduct) and asks for their GitHub account to use two-factor authentication. The new access is written in the table above in a pull request, with the date. Access is taken back when a person is inactive for a year or asks for it.

## If one maintainer cannot go on

The project must be able to answer issues, accept changes and release a version within a week of the loss of either maintainer. What each task needs, and who can do it:

| Task | What it needs | Who can do it |
|---|---|---|
| create and close issues, label and answer | write access | either |
| review and merge a pull request | write access; the required checks pass (the branch protection of `main`) | either |
| make a release | write access to push a tag; the steps in [docs/releasing.md](docs/releasing.md); the tag is signed with the key of whoever makes it | either (the key of each is in [docs/allowed_signers](docs/allowed_signers)) |
| update the dependencies | Renovate opens the pull requests; merge them | either |
| change the settings of the repository, the security settings, the branch protection of `main`, give or take access, the badge entry | admin | the owner only (a personal repository has no role between write and owner) |
| read private vulnerability reports | admin or security manager | the owner only; see [SECURITY.md](SECURITY.md) |

Nothing else is needed: the CI keeps no secret that a person could lose (only the automatic `GITHUB_TOKEN`, 0 Actions secrets), the project has no domain name or registry account, and the licence (MIT) lets anyone who has the repository carry on.

If the **owner** is the one who cannot go on, the second maintainer carries on with write access as above. Taking over the settings and the badge entry needs the owner's account to be handed over or the repository to be transferred (Settings, Transfer ownership); the owner keeps the arrangement for that in a place the second maintainer can reach. Moving the project to an organisation with two owners would remove this single point; it is not planned yet. The second maintainer's signing key is in `docs/allowed_signers` since 2026-12-28, so a release she makes is accepted by `git tag -v` and by the release workflow; no tag has been signed with that key yet (not run), so the first one is checked with `git tag -v` before it is relied on.

## Subprojects

None. The repository is the whole project; there is no other repository, package or module that belongs to it. (A sibling project, [nim-posixglob](https://github.com/zystem/nim-posixglob), wraps the C library's `fnmatch()` and is separate: it has its own repository, releases and security policy.)

## Status

Maintained. The latest release gets fixes (see "Supported versions" in [SECURITY.md](SECURITY.md)). If the project is abandoned, this file and the README will say so.
