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

## Continuity

Everything needed to run the project is in the repository and in public settings: the code, the workflows (pinned by hash), the release notes in [CHANGELOG.md](CHANGELOG.md). There are no secrets: the workflows use only the automatic `GITHUB_TOKEN`, and a release is a tag and a GitHub release, with no registry key. What one person holds alone: the GitHub account `zystem` (owner of the repository) and the bestpractices.dev entry. **No second person has access yet, so the project cannot continue without the maintainer.** That is stated plainly here because it is true; it will change when a second maintainer is added.

## Status

Maintained. The latest release gets fixes (see "Supported versions" in [SECURITY.md](SECURITY.md)). If the project is abandoned, this file and the README will say so.
