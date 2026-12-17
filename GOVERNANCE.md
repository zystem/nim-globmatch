# Governance

## Model

globmatch is a small project with one maintainer who decides. The decision rules are:

- A change is merged when the required checks pass (tests on Nim 1.6.x and stable, the short fuzz run) and the maintainer agrees. Nobody else's approval is required (see "Reviews" below).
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

Members with access to sensitive resources (the repository settings, the releases, the bestpractices.dev entry), as of 2026-12-17:

| Who | Access | State |
|---|---|---|
| [@zystem](https://github.com/zystem) | owner of the repository, signs the release tags, owns the badge entry | active |
| [@Juliesergienko](https://github.com/Juliesergienko) | write access to the repository (invited 2026-12-17) | invitation sent, not yet accepted at the time of writing |

There is no secret to share: the workflows use only the automatic `GITHUB_TOKEN`, and no registry key exists. The release signing key is held by the maintainer alone (see [docs/releasing.md](docs/releasing.md)).

## Adding people

A contributor is not given more than read access by default. Before anyone is given write access or more, the maintainer reads their earlier pull requests and reviews (are they careful, do they test, do they follow the code of conduct) and asks for their GitHub account to use two-factor authentication. The new access is written in the table above in a pull request, with the date. Access is taken back when a person is inactive for a year or asks for it.

## Continuity

Everything needed to run the project is in the repository and in public settings: the code, the workflows (pinned by hash), the release notes in [CHANGELOG.md](CHANGELOG.md). A second person (see the table) has write access, so she can merge pull requests, make a release and read the settings of the work, once she accepts the invitation. **She cannot change the repository settings, the branch protection or the badge entry, and she does not hold the signing key, so the project does not yet continue fully without the maintainer.** That limit is stated here because it is true; it will go away when a second person is given the owner role (the repository is moved to an organisation, or the owner role is shared) and a release key of their own is added to [docs/allowed_signers](docs/allowed_signers).

## Subprojects

None. The repository is the whole project; there is no other repository, package or module that belongs to it. (A sibling project, [nim-posixglob](https://github.com/zystem/nim-posixglob), wraps the C library's `fnmatch()` and is separate: it has its own repository, releases and security policy.)

## Status

Maintained. The latest release gets fixes (see "Supported versions" in [SECURITY.md](SECURITY.md)). If the project is abandoned, this file and the README will say so.
